import Foundation
import Combine
import OSLog

private let engineLog = Logger(subsystem: "gg.tame.pulse", category: "SensorEngine")

@MainActor
final class SensorEngine: ObservableObject {
    static let shared = SensorEngine()

    @Published private(set) var snapshot = SystemSnapshot()
    @Published private(set) var fanCapability: FanCapability = .unavailable(reason: "Probing…")
    @Published private(set) var isRunning = false

    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private let settings = AppSettings.shared
    private let fanController = FanController.shared
    private let alerts = AlertManager.shared
    private var didProbeFans = false

    private init() {
        // dropFirst avoids an immediate restart() when subscribing to @Published.
        settings.$refreshRate
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.restart()
            }
            .store(in: &cancellables)
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        engineLog.info("Sensor engine started (interval \(self.settings.refreshRate.rawValue, privacy: .public)s)")
        refresh()
        schedule()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        engineLog.info("Sensor engine stopped")
    }

    func restart() {
        stop()
        start()
    }

    func refresh() {
        var next = SystemSnapshot()
        next.cpu = CPUSensor.sample()
        // Keep last valid CPU temperature if this sample temporarily failed.
        if next.cpu.temperatureCelsius == nil {
            next.cpu.temperatureCelsius = snapshot.cpu.temperatureCelsius
        }
        next.gpu = GPUSensor.sample(cpuTemperature: next.cpu.temperatureCelsius)
        next.memory = MemorySensor.sample()
        next.fans = FanSensor.sample()
        next.battery = BatterySensor.sample()
        next.network = NetworkSensor.sample()
        next.storage = StorageSensor.sample()
        next.timestamp = .now
        snapshot = next

        NotificationCenter.default.post(name: .pulseSnapshotDidUpdate, object: nil)

        if !didProbeFans {
            didProbeFans = true
            // Probe once after first sample so we don't write SMC keys during launch storms.
            fanCapability = FanSensor.detectCapability(fans: next.fans)
        }

        fanController.apply(
            mode: settings.fanMode,
            manualRPM: settings.manualFanRPM,
            curve: settings.selectedCurve,
            temperature: next.cpu.temperatureCelsius,
            capability: fanCapability,
            fans: next.fans
        )

        alerts.evaluate(snapshot: next, settings: settings)
    }

    private func schedule() {
        timer?.invalidate()
        // Create + add once for .common mode (avoid scheduledTimer double-registration).
        let interval = settings.refreshRate.rawValue
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }
}
