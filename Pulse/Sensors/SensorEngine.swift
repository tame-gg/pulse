import Foundation
import Combine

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
        settings.$refreshRate
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.restart()
            }
            .store(in: &cancellables)
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        refresh()
        schedule()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }

    func restart() {
        stop()
        start()
    }

    func refresh() {
        var next = SystemSnapshot()
        next.cpu = CPUSensor.sample()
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
        timer = Timer.scheduledTimer(withTimeInterval: settings.refreshRate.rawValue, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }
}
