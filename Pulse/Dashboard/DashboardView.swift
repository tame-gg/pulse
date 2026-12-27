import SwiftUI
import AppKit

struct DashboardView: View {
    @EnvironmentObject private var engine: SensorEngine
    @EnvironmentObject private var settings: AppSettings
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 12) {
                    CPUCard(metrics: engine.snapshot.cpu, unit: settings.temperatureUnit)
                    FanCard(
                        fans: engine.snapshot.fans,
                        capability: engine.fanCapability,
                        settings: settings
                    )
                    GPUCard(metrics: engine.snapshot.gpu, unit: settings.temperatureUnit)
                    MemoryCard(metrics: engine.snapshot.memory)

                    if settings.isModuleEnabled(.battery), engine.snapshot.battery.isPresent {
                        BatteryCard(metrics: engine.snapshot.battery, unit: settings.temperatureUnit)
                    }
                    if settings.isModuleEnabled(.network) {
                        NetworkCard(metrics: engine.snapshot.network)
                    }
                    if settings.isModuleEnabled(.storage) {
                        StorageCard(metrics: engine.snapshot.storage)
                    }
                }
                .padding(14)
            }
        }
        .frame(width: 320, height: 520)
        .background(.ultraThinMaterial)
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(engine)
                .frame(width: 520, height: 560)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            PulseLogo()
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("Pulse")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Text(ArchitectureGate.chipName)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                AppDelegate.updates.checkForUpdates(nil)
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(.plain)
            .help("Check for Updates…")
            .accessibilityLabel("Check for Updates")
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .help("Settings")

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.plain)
            .help("Quit Pulse")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.bar)
    }
}

struct PulseLogo: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.85), lineWidth: 1.5)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.accentColor.opacity(0.9))
                .padding(5)
        }
    }
}

struct MetricCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

struct MetricRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.body, design: .rounded).monospacedDigit())
                .fontWeight(.medium)
        }
        .font(.system(size: 13, design: .rounded))
    }
}

struct CPUCard: View {
    let metrics: CPUMetrics
    let unit: TemperatureUnit

    var body: some View {
        MetricCard(title: "CPU") {
            VStack(spacing: 6) {
                MetricRow(label: "Temperature", value: unit.format(metrics.temperatureCelsius))
                MetricRow(label: "Usage", value: Formatters.percent(metrics.usagePercent))
                MetricRow(label: "Frequency", value: Formatters.ghz(metrics.frequencyGHz))
                if let power = metrics.powerWatts {
                    MetricRow(label: "Power", value: Formatters.watts(power))
                }
                if let p = metrics.performanceCores, let e = metrics.efficiencyCores {
                    MetricRow(label: "Cores", value: "\(p)P + \(e)E")
                }
            }
        }
    }
}

struct FanCard: View {
    let fans: [FanMetrics]
    let capability: FanCapability
    @ObservedObject var settings: AppSettings

    var body: some View {
        MetricCard(title: "Fan") {
            VStack(alignment: .leading, spacing: 8) {
                if fans.isEmpty {
                    Text("No fans detected")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(fans) { fan in
                        MetricRow(label: fan.name, value: Formatters.rpm(fan.currentRPM))
                    }
                }

                Divider().opacity(0.4)

                if capability.canControl {
                    Picker("Mode", selection: $settings.fanMode) {
                        ForEach(FanControlMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)

                    Text(settings.fanMode.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if settings.fanMode == .manual {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(Int(settings.manualFanRPM)) RPM")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                            Slider(value: $settings.manualFanRPM, in: rpmRange, step: 100)
                        }
                    }

                    if settings.fanMode == .curve {
                        Picker("Profile", selection: Binding(
                            get: { settings.selectedCurveID ?? settings.allCurves.first?.id },
                            set: { settings.selectedCurveID = $0 }
                        )) {
                            ForEach(settings.allCurves) { profile in
                                Text(profile.name).tag(Optional(profile.id))
                            }
                        }
                    }
                } else {
                    Text(capability.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var rpmRange: ClosedRange<Double> {
        if case .controllable(let min, let max) = capability {
            return min...max
        }
        return 1000...6000
    }
}

struct GPUCard: View {
    let metrics: GPUMetrics
    let unit: TemperatureUnit

    var body: some View {
        MetricCard(title: "GPU") {
            VStack(spacing: 6) {
                MetricRow(label: "Usage", value: Formatters.percent(metrics.utilizationPercent))
                MetricRow(label: "Temperature", value: unit.format(metrics.temperatureCelsius))
                if metrics.memoryTotalBytes != nil {
                    MetricRow(
                        label: "Memory",
                        value: Formatters.bytesPair(used: metrics.memoryUsedBytes, total: metrics.memoryTotalBytes)
                    )
                }
                if let power = metrics.powerWatts {
                    MetricRow(label: "Power", value: Formatters.watts(power))
                }
            }
        }
    }
}

struct MemoryCard: View {
    let metrics: MemoryMetrics

    var body: some View {
        MetricCard(title: "Memory") {
            VStack(spacing: 6) {
                MetricRow(
                    label: "Used",
                    value: Formatters.bytesPair(used: metrics.usedBytes, total: metrics.totalBytes)
                )
                MetricRow(label: "Pressure", value: metrics.pressure.displayName)
                MetricRow(label: "Swap", value: Formatters.bytes(metrics.swapUsedBytes))
            }
        }
    }
}

struct BatteryCard: View {
    let metrics: BatteryMetrics
    let unit: TemperatureUnit

    var body: some View {
        MetricCard(title: "Battery") {
            VStack(spacing: 6) {
                MetricRow(label: "Charge", value: metrics.percentage.map { "\($0)%" } ?? "—")
                MetricRow(label: "Health", value: metrics.healthPercent.map { "\($0)%" } ?? "—")
                MetricRow(label: "Cycles", value: metrics.cycleCount.map(String.init) ?? "—")
                MetricRow(label: "Temperature", value: unit.format(metrics.temperatureCelsius))
            }
        }
    }
}

struct NetworkCard: View {
    let metrics: NetworkMetrics

    var body: some View {
        MetricCard(title: "Network") {
            VStack(spacing: 6) {
                MetricRow(label: "Download", value: Formatters.rate(metrics.downloadBytesPerSecond))
                MetricRow(label: "Upload", value: Formatters.rate(metrics.uploadBytesPerSecond))
            }
        }
    }
}

struct StorageCard: View {
    let metrics: StorageMetrics

    var body: some View {
        MetricCard(title: "Storage") {
            VStack(spacing: 6) {
                MetricRow(label: metrics.volumeName ?? "Disk", value: Formatters.bytesPair(used: metrics.usedBytes, total: metrics.totalBytes))
            }
        }
    }
}
