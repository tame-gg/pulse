import Foundation

/// Gates the app to Apple Silicon. Intel Macs are not supported.
enum ArchitectureGate {
    static var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    static var chipName: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        let brand = String(cString: buffer)
        if brand.isEmpty {
            return isAppleSilicon ? "Apple Silicon" : "Unknown"
        }
        return brand
    }

    static var machineModel: String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }

    /// Returns a user-facing message when running on unsupported hardware.
    static var unsupportedMessage: String {
        """
        Pulse is designed exclusively for Apple Silicon Macs \
        (M1, M2, M3, M4, and future Apple chips).

        This Mac appears to be Intel-based (\(chipName)).

        Please use Pulse on an Apple Silicon Mac.
        """
    }
}
