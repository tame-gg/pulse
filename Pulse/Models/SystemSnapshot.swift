import Foundation

struct SystemSnapshot: Equatable {
    var cpu: CPUMetrics = .init()
    var gpu: GPUMetrics = .init()
    var memory: MemoryMetrics = .init()
    var fans: [FanMetrics] = []
    var battery: BatteryMetrics = .init()
    var network: NetworkMetrics = .init()
    var storage: StorageMetrics = .init()
    var timestamp: Date = .now
}

struct CPUMetrics: Equatable {
    var temperatureCelsius: Double?
    var usagePercent: Double?
    var frequencyGHz: Double?
    var powerWatts: Double?
    var performanceCores: Int?
    var efficiencyCores: Int?
}

struct GPUMetrics: Equatable {
    var utilizationPercent: Double?
    var temperatureCelsius: Double?
    var memoryUsedBytes: UInt64?
    var memoryTotalBytes: UInt64?
    var powerWatts: Double?
}

struct MemoryMetrics: Equatable {
    var usedBytes: UInt64?
    var totalBytes: UInt64?
    var swapUsedBytes: UInt64?
    var pressure: MemoryPressureLevel = .unknown
}

struct FanMetrics: Equatable, Identifiable {
    var id: Int
    var name: String
    var currentRPM: Double?
    var minRPM: Double?
    var maxRPM: Double?
    var targetRPM: Double?
    var isControllable: Bool
}

struct BatteryMetrics: Equatable {
    var isPresent: Bool = false
    var percentage: Int?
    var healthPercent: Int?
    var cycleCount: Int?
    var temperatureCelsius: Double?
    var isCharging: Bool?
    var timeRemainingMinutes: Int?
}

struct NetworkMetrics: Equatable {
    var uploadBytesPerSecond: Double?
    var downloadBytesPerSecond: Double?
    var pingMilliseconds: Double?
}

struct StorageMetrics: Equatable {
    var usedBytes: UInt64?
    var totalBytes: UInt64?
    var volumeName: String?
}

enum FanCapability: Equatable {
    case unavailable(reason: String)
    case readOnly
    case controllable(minRPM: Double, maxRPM: Double)

    var canControl: Bool {
        if case .controllable = self { return true }
        return false
    }

    var explanation: String {
        switch self {
        case .unavailable(let reason):
            return reason
        case .readOnly:
            return "This Mac reports fan speed, but Apple Silicon does not expose safe manual fan control through public APIs. Pulse will show RPM and temperature only."
        case .controllable:
            return "Manual fan control is available on this Mac."
        }
    }
}
