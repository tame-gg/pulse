import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var engine: SensorEngine
    @State private var selectedTab: SettingsTab = .general

    enum SettingsTab: String, CaseIterable, Identifiable {
        case general
        case menuBar
        case fans
        case alerts

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: return "General"
            case .menuBar: return "Menu Bar"
            case .fans: return "Fans"
            case .alerts: return "Alerts"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            Divider()

            Group {
                switch selectedTab {
                case .general:
                    GeneralSettingsPane(settings: settings)
                case .menuBar:
                    MenuBarSettingsPane(settings: settings)
                case .fans:
                    FanSettingsPane(settings: settings, capability: engine.fanCapability)
                case .alerts:
                    AlertsSettingsPane(settings: settings)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct GeneralSettingsPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Temperature", selection: $settings.temperatureUnit) {
                    ForEach(TemperatureUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }
                Picker("Refresh rate", selection: $settings.refreshRate) {
                    ForEach(RefreshRate.allCases) { rate in
                        Text(rate.displayName).tag(rate)
                    }
                }
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $settings.launchAtLogin)
            }

            Section("About") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0")
                LabeledContent("Architecture", value: "Apple Silicon (arm64)")
                LabeledContent("Chip", value: ArchitectureGate.chipName)
                LabeledContent("Model", value: ArchitectureGate.machineModel)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct MenuBarSettingsPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Layout") {
                Picker("Style", selection: $settings.menuBarLayout) {
                    ForEach(MenuBarLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout)
                    }
                }
            }

            Section("Modules") {
                ForEach(MenuBarModule.allCases) { module in
                    Toggle(module.displayName, isOn: Binding(
                        get: { settings.isModuleEnabled(module) },
                        set: { enabled in
                            if enabled {
                                if !settings.enabledModules.contains(module) {
                                    settings.enabledModules.append(module)
                                }
                            } else if settings.enabledModules.count > 1 {
                                settings.enabledModules.removeAll { $0 == module }
                            }
                        }
                    ))
                }
            }

            Section("Order") {
                ForEach(settings.enabledModules) { module in
                    Text(module.displayName)
                }
                .onMove { source, destination in
                    settings.moveModule(from: source, to: destination)
                }
                Text("Drag to reorder in a future update. Currently enable order is left-to-right.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct FanSettingsPane: View {
    @ObservedObject var settings: AppSettings
    let capability: FanCapability
    @State private var editingCurve: FanCurveProfile?

    var body: some View {
        Form {
            Section("Capability") {
                Text(capability.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if capability.canControl {
                Section("Control") {
                    Picker("Mode", selection: $settings.fanMode) {
                        ForEach(FanControlMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    if settings.fanMode == .manual {
                        HStack {
                            Text("Target RPM")
                            Slider(value: $settings.manualFanRPM, in: 1000...7000, step: 100)
                            Text("\(Int(settings.manualFanRPM))")
                                .monospacedDigit()
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }

                Section("Profiles") {
                    ForEach(settings.allCurves) { profile in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(profile.name)
                                Text(profileSummary(profile))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if settings.selectedCurveID == profile.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                            Button("Select") {
                                settings.selectedCurveID = profile.id
                                settings.fanMode = .curve
                            }
                            if !profile.isBuiltIn {
                                Button("Edit") { editingCurve = profile }
                            }
                        }
                    }

                    Button("New Custom Curve") {
                        let curve = FanCurveProfile(
                            name: "Custom",
                            points: [
                                FanCurvePoint(temperatureCelsius: 40, rpm: 1500),
                                FanCurvePoint(temperatureCelsius: 60, rpm: 2500),
                                FanCurvePoint(temperatureCelsius: 75, rpm: 4000),
                                FanCurvePoint(temperatureCelsius: 90, rpm: 6000)
                            ]
                        )
                        settings.customCurves.append(curve)
                        editingCurve = curve
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .sheet(item: $editingCurve) { profile in
            FanCurveEditor(profile: profile) { updated in
                if let index = settings.customCurves.firstIndex(where: { $0.id == updated.id }) {
                    settings.customCurves[index] = updated
                }
            }
        }
    }

    private func profileSummary(_ profile: FanCurveProfile) -> String {
        profile.points
            .map { "\(Int($0.temperatureCelsius))°→\(Int($0.rpm))" }
            .joined(separator: "  ")
    }
}

struct AlertsSettingsPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Temperature") {
                Toggle("CPU temperature high", isOn: $settings.alertCPUTempEnabled)
                if settings.alertCPUTempEnabled {
                    HStack {
                        Text("Threshold")
                        Slider(value: $settings.alertCPUTempThreshold, in: 70...105, step: 1)
                        Text("\(Int(settings.alertCPUTempThreshold))°C")
                            .monospacedDigit()
                    }
                }
                Toggle("Battery temperature warning", isOn: $settings.alertBatteryTempEnabled)
                if settings.alertBatteryTempEnabled {
                    HStack {
                        Text("Threshold")
                        Slider(value: $settings.alertBatteryTempThreshold, in: 35...55, step: 1)
                        Text("\(Int(settings.alertBatteryTempThreshold))°C")
                            .monospacedDigit()
                    }
                }
            }

            Section("System") {
                Toggle("Fan stopped unexpectedly", isOn: $settings.alertFanStoppedEnabled)
                Toggle("Memory pressure high", isOn: $settings.alertMemoryPressureEnabled)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
