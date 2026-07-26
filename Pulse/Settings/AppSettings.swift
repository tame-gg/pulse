import Foundation
import Combine
import ServiceManagement

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var temperatureUnit: TemperatureUnit {
        didSet { defaults.set(temperatureUnit.rawValue, forKey: Keys.temperatureUnit) }
    }

    @Published var menuBarLayout: MenuBarLayout {
        didSet { defaults.set(menuBarLayout.rawValue, forKey: Keys.menuBarLayout) }
    }

    @Published var enabledModules: [MenuBarModule] {
        didSet {
            let values = enabledModules.map(\.rawValue)
            defaults.set(values, forKey: Keys.enabledModules)
        }
    }

    @Published var refreshRate: RefreshRate {
        didSet { defaults.set(refreshRate.rawValue, forKey: Keys.refreshRate) }
    }

    @Published var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
    }

    @Published var fanMode: FanControlMode {
        didSet { defaults.set(fanMode.rawValue, forKey: Keys.fanMode) }
    }

    @Published var manualFanRPM: Double {
        didSet { defaults.set(manualFanRPM, forKey: Keys.manualFanRPM) }
    }

    @Published var selectedCurveID: UUID? {
        didSet {
            if let selectedCurveID {
                defaults.set(selectedCurveID.uuidString, forKey: Keys.selectedCurveID)
            } else {
                defaults.removeObject(forKey: Keys.selectedCurveID)
            }
        }
    }

    @Published var customCurves: [FanCurveProfile] {
        didSet { saveCurves() }
    }

    @Published var alertCPUTempEnabled: Bool {
        didSet { defaults.set(alertCPUTempEnabled, forKey: Keys.alertCPUTempEnabled) }
    }

    @Published var alertCPUTempThreshold: Double {
        didSet { defaults.set(alertCPUTempThreshold, forKey: Keys.alertCPUTempThreshold) }
    }

    @Published var alertFanStoppedEnabled: Bool {
        didSet { defaults.set(alertFanStoppedEnabled, forKey: Keys.alertFanStoppedEnabled) }
    }

    @Published var alertMemoryPressureEnabled: Bool {
        didSet { defaults.set(alertMemoryPressureEnabled, forKey: Keys.alertMemoryPressureEnabled) }
    }

    @Published var alertBatteryTempEnabled: Bool {
        didSet { defaults.set(alertBatteryTempEnabled, forKey: Keys.alertBatteryTempEnabled) }
    }

    @Published var alertBatteryTempThreshold: Double {
        didSet { defaults.set(alertBatteryTempThreshold, forKey: Keys.alertBatteryTempThreshold) }
    }

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let temperatureUnit = "temperatureUnit"
        static let menuBarLayout = "menuBarLayout"
        static let enabledModules = "enabledModules"
        static let refreshRate = "refreshRate"
        static let fanMode = "fanMode"
        static let manualFanRPM = "manualFanRPM"
        static let selectedCurveID = "selectedCurveID"
        static let customCurves = "customCurves"
        static let alertCPUTempEnabled = "alertCPUTempEnabled"
        static let alertCPUTempThreshold = "alertCPUTempThreshold"
        static let alertFanStoppedEnabled = "alertFanStoppedEnabled"
        static let alertMemoryPressureEnabled = "alertMemoryPressureEnabled"
        static let alertBatteryTempEnabled = "alertBatteryTempEnabled"
        static let alertBatteryTempThreshold = "alertBatteryTempThreshold"
    }

    private init() {
        let unit = defaults.string(forKey: Keys.temperatureUnit).flatMap(TemperatureUnit.init) ?? .celsius
        temperatureUnit = unit

        let layout = defaults.string(forKey: Keys.menuBarLayout).flatMap(MenuBarLayout.init) ?? .compact
        menuBarLayout = layout

        if let stored = defaults.array(forKey: Keys.enabledModules) as? [String] {
            let modules = stored.compactMap(MenuBarModule.init)
            enabledModules = modules.isEmpty ? MenuBarModule.defaultEnabled : modules
        } else {
            enabledModules = MenuBarModule.defaultEnabled
        }

        let rateValue = defaults.object(forKey: Keys.refreshRate) as? Double
        refreshRate = rateValue.flatMap(RefreshRate.init) ?? .oneSecond

        fanMode = defaults.string(forKey: Keys.fanMode).flatMap(FanControlMode.init) ?? .automatic
        manualFanRPM = defaults.object(forKey: Keys.manualFanRPM) as? Double ?? 2500

        if let curveString = defaults.string(forKey: Keys.selectedCurveID) {
            selectedCurveID = UUID(uuidString: curveString)
        } else {
            selectedCurveID = FanCurveProfile.builtIn.first?.id
        }

        if let data = defaults.data(forKey: Keys.customCurves),
           let decoded = try? JSONDecoder().decode([FanCurveProfile].self, from: data) {
            customCurves = decoded
        } else {
            customCurves = []
        }

        alertCPUTempEnabled = defaults.object(forKey: Keys.alertCPUTempEnabled) as? Bool ?? true
        alertCPUTempThreshold = defaults.object(forKey: Keys.alertCPUTempThreshold) as? Double ?? 95
        alertFanStoppedEnabled = defaults.object(forKey: Keys.alertFanStoppedEnabled) as? Bool ?? true
        alertMemoryPressureEnabled = defaults.object(forKey: Keys.alertMemoryPressureEnabled) as? Bool ?? true
        alertBatteryTempEnabled = defaults.object(forKey: Keys.alertBatteryTempEnabled) as? Bool ?? true
        alertBatteryTempThreshold = defaults.object(forKey: Keys.alertBatteryTempThreshold) as? Double ?? 45

        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var allCurves: [FanCurveProfile] {
        FanCurveProfile.builtIn + customCurves
    }

    var selectedCurve: FanCurveProfile? {
        guard let selectedCurveID else { return allCurves.first }
        return allCurves.first { $0.id == selectedCurveID } ?? allCurves.first
    }

    func moveModule(from source: IndexSet, to destination: Int) {
        enabledModules.move(fromOffsets: source, toOffset: destination)
    }

    func toggleModule(_ module: MenuBarModule) {
        if let index = enabledModules.firstIndex(of: module) {
            if enabledModules.count > 1 {
                enabledModules.remove(at: index)
            }
        } else {
            enabledModules.append(module)
        }
    }

    func isModuleEnabled(_ module: MenuBarModule) -> Bool {
        enabledModules.contains(module)
    }

    private func saveCurves() {
        if let data = try? JSONEncoder().encode(customCurves) {
            defaults.set(data, forKey: Keys.customCurves)
        }
    }

    private func applyLaunchAtLogin() {
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Keep UI state honest if registration fails.
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
