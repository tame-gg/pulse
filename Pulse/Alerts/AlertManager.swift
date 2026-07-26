import Foundation
import UserNotifications

@MainActor
final class AlertManager {
    static let shared = AlertManager()

    private var lastCPUAlert: Date?
    private var lastFanAlert: Date?
    private var lastMemoryAlert: Date?
    private var lastBatteryAlert: Date?
    private let cooldown: TimeInterval = 10 * 60

    private init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func evaluate(snapshot: SystemSnapshot, settings: AppSettings) {
        if settings.alertCPUTempEnabled,
           let temp = snapshot.cpu.temperatureCelsius,
           temp >= settings.alertCPUTempThreshold,
           shouldFire(last: lastCPUAlert) {
            notify(
                id: "cpu-temp",
                title: "CPU temperature high",
                body: "CPU reached \(Int(temp.rounded()))°C"
            )
            lastCPUAlert = .now
        }

        if settings.alertFanStoppedEnabled,
           !snapshot.fans.isEmpty,
           snapshot.fans.contains(where: { ($0.currentRPM ?? 0) < 100 }),
           shouldFire(last: lastFanAlert) {
            notify(
                id: "fan-stopped",
                title: "Fan stopped",
                body: "Fan RPM dropped unexpectedly"
            )
            lastFanAlert = .now
        }

        if settings.alertMemoryPressureEnabled,
           snapshot.memory.pressure == .critical,
           shouldFire(last: lastMemoryAlert) {
            notify(
                id: "memory-pressure",
                title: "Memory pressure",
                body: "Memory pressure is high"
            )
            lastMemoryAlert = .now
        }

        if settings.alertBatteryTempEnabled,
           snapshot.battery.isPresent,
           let temp = snapshot.battery.temperatureCelsius,
           temp >= settings.alertBatteryTempThreshold,
           shouldFire(last: lastBatteryAlert) {
            notify(
                id: "battery-temp",
                title: "Battery temperature warning",
                body: "Battery reached \(Int(temp.rounded()))°C"
            )
            lastBatteryAlert = .now
        }
    }

    private func shouldFire(last: Date?) -> Bool {
        guard let last else { return true }
        return Date().timeIntervalSince(last) >= cooldown
    }

    private func notify(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "\(id)-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
