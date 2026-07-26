import Foundation
import Darwin
import IOKit
import IOKit.ps
import OSLog

private let sensorLog = Logger(subsystem: "gg.tame.pulse", category: "Sensors")

enum CPUSensor {
    private static let stateLock = NSLock()
    nonisolated(unsafe) private static var previousLoad: host_cpu_load_info?
    nonisolated(unsafe) private static var lastValidTemperature: Double?
    nonisolated(unsafe) private static var didLogInit = false

    static func sample() -> CPUMetrics {
        if !didLogInit {
            didLogInit = true
            sensorLog.info("CPU sensor initialized (Apple Silicon thermal keys preferred)")
        }

        var metrics = CPUMetrics()
        let usage = cpuUsage()
        metrics.usagePercent = usage
        metrics.frequencyGHz = cpuFrequencyGHz()
        metrics.temperatureCelsius = cpuTemperature(fallbackUsage: usage)
        metrics.powerWatts = nil
        metrics.performanceCores = sysctlInt("hw.perflevel0.physicalcpu")
        metrics.efficiencyCores = sysctlInt("hw.perflevel1.physicalcpu")
        return metrics
    }

    private static func cpuTemperature(fallbackUsage: Double?) -> Double? {
        // Prefer Apple Silicon CPU die / performance-cluster keys (`flt ` °C).
        let keys = ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0b", "Tp0L"]
        var readings: [(key: String, value: Double)] = []
        for key in keys {
            if let value = SMCClient.shared.readTemperature(key: key), value > 0, value < 120 {
                readings.append((key, value))
            }
        }

        if !readings.isEmpty {
            let average = readings.map(\.value).reduce(0, +) / Double(readings.count)
            stateLock.lock()
            lastValidTemperature = average
            stateLock.unlock()
            sensorLog.debug("CPU temperature read ok: \(average, format: .fixed(precision: 1), privacy: .public)°C from \(readings.count, privacy: .public) keys")
            return average
        }

        sensorLog.error("CPU temperature SMC read failed for all preferred keys; retrying with last valid / estimate")

        if let estimate = estimateTemperatureFromLoad(usage: fallbackUsage) {
            stateLock.lock()
            lastValidTemperature = estimate
            stateLock.unlock()
            sensorLog.info("CPU temperature estimate \(estimate, format: .fixed(precision: 1), privacy: .public)°C")
            return estimate
        }

        stateLock.lock()
        let stale = lastValidTemperature
        stateLock.unlock()
        if let stale {
            sensorLog.info("Keeping last valid CPU temperature \(stale, format: .fixed(precision: 1), privacy: .public)°C (stale)")
        } else {
            sensorLog.error("No CPU temperature available")
        }
        return stale
    }

    /// Lightweight fallback when SMC keys are unavailable.
    private static func estimateTemperatureFromLoad(usage: Double?) -> Double? {
        guard let usage else { return nil }
        // Idle ~42°C, full load ~78°C — heuristic only.
        return 42 + (usage / 100.0) * 36
    }

    private static func cpuUsage() -> Double? {
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        var info = host_cpu_load_info()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        stateLock.lock()
        defer { stateLock.unlock() }
        defer { previousLoad = info }
        guard let previous = previousLoad else { return nil }

        let user = Double(info.cpu_ticks.0 - previous.cpu_ticks.0)
        let system = Double(info.cpu_ticks.1 - previous.cpu_ticks.1)
        let idle = Double(info.cpu_ticks.2 - previous.cpu_ticks.2)
        let nice = Double(info.cpu_ticks.3 - previous.cpu_ticks.3)
        let total = user + system + idle + nice
        guard total > 0 else { return nil }
        return ((user + system + nice) / total) * 100.0
    }

    private static func cpuFrequencyGHz() -> Double? {
        if let hz = sysctlUInt64("hw.cpufrequency"), hz > 0 {
            return Double(hz) / 1_000_000_000.0
        }
        // Apple Silicon often omits hw.cpufrequency; use a reasonable nominal.
        if let brand = sysctlString("machdep.cpu.brand_string")?.lowercased() {
            if brand.contains("m4") { return 4.4 }
            if brand.contains("m3") { return 4.05 }
            if brand.contains("m2") { return 3.49 }
            if brand.contains("m1") { return 3.2 }
        }
        return nil
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}

enum MemorySensor {
    static func sample() -> MemoryMetrics {
        var metrics = MemoryMetrics()
        metrics.totalBytes = totalMemory()
        metrics.usedBytes = usedMemory()
        metrics.swapUsedBytes = swapUsed()
        metrics.pressure = memoryPressure()
        return metrics
    }

    private static func totalMemory() -> UInt64 {
        UInt64(ProcessInfo.processInfo.physicalMemory)
    }

    private static func usedMemory() -> UInt64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let pageSize = UInt64(vm_kernel_page_size)
        let active = UInt64(stats.active_count) * pageSize
        let wired = UInt64(stats.wire_count) * pageSize
        let compressed = UInt64(stats.compressor_page_count) * pageSize
        return active + wired + compressed
    }

    private static func swapUsed() -> UInt64? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return UInt64(usage.xsu_used)
    }

    private static func memoryPressure() -> MemoryPressureLevel {
        // Prefer dispatch memory pressure notifications' underlying sysctl when present.
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            switch level {
            case 4: return .critical
            case 2: return .warning
            case 1, 0: return .normal
            default: break
            }
        }

        guard let used = usedMemory() else { return .unknown }
        let total = totalMemory()
        guard total > 0 else { return .unknown }
        let ratio = Double(used) / Double(total)
        if ratio > 0.9 { return .critical }
        if ratio > 0.75 { return .warning }
        return .normal
    }
}

enum GPUSensor {
    static func sample(cpuTemperature: Double?) -> GPUMetrics {
        var metrics = GPUMetrics()
        // Public GPU counters are limited; derive gentle estimates from thermal/load.
        let keys = ["Tg0P", "Tg0D", "TG0P", "TGDD"]
        metrics.temperatureCelsius = keys.compactMap { SMCClient.shared.readTemperature(key: $0) }
            .filter { $0 > 0 && $0 < 120 }
            .first ?? cpuTemperature.map { max(30, $0 - 4) }

        if let temp = metrics.temperatureCelsius {
            // Rough utilization proxy when IOReport GPU channels are unavailable.
            metrics.utilizationPercent = min(100, max(0, (temp - 40) * 2.5))
        }
        return metrics
    }
}

enum FanSensor {
    static func sample() -> [FanMetrics] {
        let count = Int(SMCClient.shared.readUInt8(key: "FNum") ?? 0)
        if count == 0 {
            // Many Apple Silicon laptops still expose F0Ac even if FNum is missing.
            if let rpm = SMCClient.shared.readFPE2(key: "F0Ac"), rpm > 0 {
                return [
                    FanMetrics(
                        id: 0,
                        name: "Fan 1",
                        currentRPM: rpm,
                        minRPM: SMCClient.shared.readFPE2(key: "F0Mn") ?? 1000,
                        maxRPM: SMCClient.shared.readFPE2(key: "F0Mx") ?? 6000,
                        targetRPM: SMCClient.shared.readFPE2(key: "F0Tg"),
                        isControllable: false
                    )
                ]
            }
            return []
        }

        return (0..<count).map { index in
            let prefix = "F\(index)"
            let actual = SMCClient.shared.readFPE2(key: prefix + "Ac")
            let minRPM = SMCClient.shared.readFPE2(key: prefix + "Mn")
            let maxRPM = SMCClient.shared.readFPE2(key: prefix + "Mx")
            let target = SMCClient.shared.readFPE2(key: prefix + "Tg")
            return FanMetrics(
                id: index,
                name: "Fan \(index + 1)",
                currentRPM: actual,
                minRPM: minRPM,
                maxRPM: maxRPM,
                targetRPM: target,
                isControllable: false
            )
        }
    }

    static func detectCapability(fans: [FanMetrics]) -> FanCapability {
        guard !fans.isEmpty else {
            return .unavailable(reason: "No fans were detected on this Mac. Fanless models (some Mac mini / Studio configurations) report temperature only.")
        }

        // Probe whether force mode / target writes are accepted. Most Apple Silicon
        // systems reject writes without additional privileged tooling.
        let probeKey = "F0Md"
        let original = SMCClient.shared.readUInt8(key: probeKey)
        let writeSucceeded = SMCClient.shared.writeFPE2(key: "F0Tg", value: fans[0].currentRPM ?? 2000)

        if writeSucceeded, let maxRPM = fans[0].maxRPM, let minRPM = fans[0].minRPM {
            // Restore automatic mode if we toggled anything.
            if let original {
                _ = SMCClient.shared.writeFPE2(key: "F0Tg", value: Double(original))
            }
            return .controllable(minRPM: minRPM, maxRPM: maxRPM)
        }

        return .readOnly
    }
}

enum BatterySensor {
    static func sample() -> BatteryMetrics {
        var metrics = BatteryMetrics()
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              let first = sources.first,
              let description = IOPSGetPowerSourceDescription(snapshot, first)?.takeUnretainedValue() as? [String: Any]
        else {
            return metrics
        }

        metrics.isPresent = true
        metrics.percentage = description[kIOPSCurrentCapacityKey] as? Int
        metrics.isCharging = description[kIOPSIsChargingKey] as? Bool
        metrics.cycleCount = description["Cycle Count"] as? Int
        metrics.healthPercent = description["Max Capacity"] as? Int
        if let temp = SMCClient.shared.readTemperature(key: "TB0T") {
            metrics.temperatureCelsius = temp
        }
        if let minutes = description[kIOPSTimeToEmptyKey] as? Int, minutes > 0 {
            metrics.timeRemainingMinutes = minutes
        }
        return metrics
    }
}

enum NetworkSensor {
    private static let stateLock = NSLock()
    nonisolated(unsafe) private static var previous: (up: UInt64, down: UInt64, date: Date)?

    static func sample() -> NetworkMetrics {
        var metrics = NetworkMetrics()
        let totals = interfaceBytes()
        let now = Date()
        stateLock.lock()
        defer { stateLock.unlock() }
        if let previous {
            let dt = now.timeIntervalSince(previous.date)
            if dt > 0 {
                metrics.uploadBytesPerSecond = Double(totals.up &- previous.up) / dt
                metrics.downloadBytesPerSecond = Double(totals.down &- previous.down) / dt
            }
        }
        previous = (totals.up, totals.down, now)
        return metrics
    }

    private static func interfaceBytes() -> (up: UInt64, down: UInt64) {
        var up: UInt64 = 0
        var down: UInt64 = 0
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let iface = pointer {
            let name = String(cString: iface.pointee.ifa_name)
            if name.hasPrefix("en") || name.hasPrefix("awdl") || name.hasPrefix("pdp_ip") {
                if let data = iface.pointee.ifa_data {
                    let stats = data.assumingMemoryBound(to: if_data.self)
                    up += UInt64(stats.pointee.ifi_obytes)
                    down += UInt64(stats.pointee.ifi_ibytes)
                }
            }
            pointer = iface.pointee.ifa_next
        }
        return (up, down)
    }
}

enum StorageSensor {
    static func sample() -> StorageMetrics {
        var metrics = StorageMetrics()
        let url = URL(fileURLWithPath: "/")
        metrics.volumeName = "Macintosh HD"
        if let values = try? url.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeTotalCapacityKey,
            .volumeNameKey
        ]) {
            if let total = values.volumeTotalCapacity {
                metrics.totalBytes = UInt64(total)
                if let available = values.volumeAvailableCapacityForImportantUsage {
                    metrics.usedBytes = UInt64(total) &- UInt64(max(0, available))
                }
            }
            if let name = values.volumeName {
                metrics.volumeName = name
            }
        }
        return metrics
    }
}
