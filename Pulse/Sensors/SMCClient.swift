import Foundation
import Darwin
import IOKit
import OSLog

private let smcLog = Logger(subsystem: "gg.tame.pulse", category: "SMC")

/// Thin wrapper around Apple SMC via IOKit.
///
/// The wire struct must match the classic 80-byte C layout used by `IOConnectCallStructMethod`.
/// Apple Silicon thermal keys are typically `flt ` (IEEE float °C), not `sp78`.
final class SMCClient: @unchecked Sendable {
    static let shared = SMCClient()

    private var connection: io_connect_t = 0
    private let lock = NSLock()

    private init() {
        let ok = open()
        smcLog.info("SMC initialization \(ok ? "succeeded" : "failed", privacy: .public)")
    }

    deinit {
        close()
    }

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return connection != 0
    }

    @discardableResult
    func open() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if connection != 0 { return true }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else {
            smcLog.error("AppleSMC service not found")
            return false
        }
        defer { IOObjectRelease(service) }

        let result = IOServiceOpen(service, mach_task_self_, 0, &connection)
        if result != KERN_SUCCESS {
            smcLog.error("IOServiceOpen failed: \(result, privacy: .public)")
            connection = 0
            return false
        }
        return true
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
            smcLog.info("SMC connection closed")
        }
    }

    func readTemperature(key: String) -> Double? {
        guard let data = read(key: key) else { return nil }
        switch data.dataType {
        case .flt:
            guard data.bytes.count >= 4 else { return nil }
            let value = Double(data.bytes.withUnsafeBytes { $0.load(as: Float.self) })
            return value
        case .sp78:
            guard data.bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(data.bytes[0]) << 8) | UInt16(data.bytes[1]))
            return Double(raw) / 256.0
        case .other:
            // Legacy fallback for unknown 2-byte encodings.
            guard data.bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(data.bytes[0]) << 8) | UInt16(data.bytes[1]))
            return Double(raw) / 256.0
        }
    }

    func readFPE2(key: String) -> Double? {
        guard let data = read(key: key) else { return nil }
        if data.dataType == .flt, data.bytes.count >= 4 {
            return Double(data.bytes.withUnsafeBytes { $0.load(as: Float.self) })
        }
        guard data.bytes.count >= 2 else { return nil }
        let raw = (UInt16(data.bytes[0]) << 8) | UInt16(data.bytes[1])
        return Double(raw) / 4.0
    }

    func readUInt16(key: String) -> UInt16? {
        guard let data = read(key: key), data.bytes.count >= 2 else { return nil }
        return (UInt16(data.bytes[0]) << 8) | UInt16(data.bytes[1])
    }

    func readUInt8(key: String) -> UInt8? {
        guard let data = read(key: key), let first = data.bytes.first else { return nil }
        return first
    }

    func writeFPE2(key: String, value: Double) -> Bool {
        let scaled = UInt16(max(0, value) * 4)
        let bytes: [UInt8] = [
            UInt8((scaled >> 8) & 0xFF),
            UInt8(scaled & 0xFF)
        ]
        return write(key: key, bytes: bytes)
    }

    // MARK: - 80-byte SMCKeyData_t (must match C layout)

    /// Flat mirror of the classic C `SMCKeyData_t` (80 bytes). Nested Swift arrays
    /// must never be used here — they are heap pointers and break the IOKit ABI.
    private struct SMCKeyData {
        var key: UInt32 = 0
        var versMajor: UInt8 = 0
        var versMinor: UInt8 = 0
        var versBuild: UInt8 = 0
        var versReserved: UInt8 = 0
        var versRelease: UInt16 = 0
        var versPad: UInt16 = 0
        var pLimitVersion: UInt16 = 0
        var pLimitLength: UInt16 = 0
        var cpuPLimit: UInt32 = 0
        var gpuPLimit: UInt32 = 0
        var memPLimit: UInt32 = 0
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
        var keyInfoPad0: UInt8 = 0
        var keyInfoPad1: UInt8 = 0
        var keyInfoPad2: UInt8 = 0
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var padBeforeData32: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) =
            (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    }

    private enum SMCDataType {
        case flt
        case sp78
        case other

        init(fourCC: UInt32) {
            let b0 = UInt8((fourCC >> 24) & 0xFF)
            let b1 = UInt8((fourCC >> 16) & 0xFF)
            let b2 = UInt8((fourCC >> 8) & 0xFF)
            let b3 = UInt8(fourCC & 0xFF)
            let name = String(bytes: [b0, b1, b2, b3], encoding: .macOSRoman)?
                .trimmingCharacters(in: .whitespaces) ?? ""
            switch name {
            case "flt": self = .flt
            case "sp78": self = .sp78
            default: self = .other
            }
        }
    }

    private struct SMCReadResult {
        var bytes: [UInt8]
        var dataType: SMCDataType
    }

    private let kernelIndex: UInt32 = 2
    private let readCommand: UInt8 = 5
    private let writeCommand: UInt8 = 6
    private let keyInfoCommand: UInt8 = 9

    private func fourCharCode(_ string: String) -> UInt32 {
        var result: UInt32 = 0
        for scalar in string.unicodeScalars.prefix(4) {
            result = (result << 8) + UInt32(scalar.value)
        }
        return result
    }

    private func keyInfo(for key: String) -> (dataSize: UInt32, dataType: UInt32)? {
        assert(MemoryLayout<SMCKeyData>.stride == 80, "SMCKeyData must remain 80 bytes")
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0 || openUnlocked() else { return nil }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = fourCharCode(key)
        input.data8 = keyInfoCommand

        let inputSize = MemoryLayout<SMCKeyData>.stride
        var outputSize = MemoryLayout<SMCKeyData>.stride

        let kr = withUnsafeMutablePointer(to: &input) { inputPtr in
            withUnsafeMutablePointer(to: &output) { outputPtr in
                IOConnectCallStructMethod(
                    connection,
                    kernelIndex,
                    inputPtr,
                    inputSize,
                    outputPtr,
                    &outputSize
                )
            }
        }
        guard kr == KERN_SUCCESS, output.dataSize > 0 else { return nil }
        return (output.dataSize, output.dataType)
    }

    private func openUnlocked() -> Bool {
        if connection != 0 { return true }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        return IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS
    }

    private func read(key: String) -> SMCReadResult? {
        guard let info = keyInfo(for: key) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0 else { return nil }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = fourCharCode(key)
        input.dataSize = info.dataSize
        input.data8 = readCommand

        let inputSize = MemoryLayout<SMCKeyData>.stride
        var outputSize = MemoryLayout<SMCKeyData>.stride

        let kr = withUnsafeMutablePointer(to: &input) { inputPtr in
            withUnsafeMutablePointer(to: &output) { outputPtr in
                IOConnectCallStructMethod(
                    connection,
                    kernelIndex,
                    inputPtr,
                    inputSize,
                    outputPtr,
                    &outputSize
                )
            }
        }
        guard kr == KERN_SUCCESS else { return nil }

        let size = Int(info.dataSize)
        guard size > 0 else { return nil }
        let tuple = output.bytes
        let all: [UInt8] = [
            tuple.0, tuple.1, tuple.2, tuple.3, tuple.4, tuple.5, tuple.6, tuple.7,
            tuple.8, tuple.9, tuple.10, tuple.11, tuple.12, tuple.13, tuple.14, tuple.15,
            tuple.16, tuple.17, tuple.18, tuple.19, tuple.20, tuple.21, tuple.22, tuple.23,
            tuple.24, tuple.25, tuple.26, tuple.27, tuple.28, tuple.29, tuple.30, tuple.31
        ]
        return SMCReadResult(
            bytes: Array(all.prefix(size)),
            dataType: SMCDataType(fourCC: info.dataType)
        )
    }

    private func write(key: String, bytes: [UInt8]) -> Bool {
        guard let info = keyInfo(for: key) else { return false }
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0 else { return false }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = fourCharCode(key)
        input.dataSize = info.dataSize
        input.data8 = writeCommand

        var mutable = bytes
        while mutable.count < 32 { mutable.append(0) }
        input.bytes = (
            mutable[0], mutable[1], mutable[2], mutable[3],
            mutable[4], mutable[5], mutable[6], mutable[7],
            mutable[8], mutable[9], mutable[10], mutable[11],
            mutable[12], mutable[13], mutable[14], mutable[15],
            mutable[16], mutable[17], mutable[18], mutable[19],
            mutable[20], mutable[21], mutable[22], mutable[23],
            mutable[24], mutable[25], mutable[26], mutable[27],
            mutable[28], mutable[29], mutable[30], mutable[31]
        )

        let inputSize = MemoryLayout<SMCKeyData>.stride
        var outputSize = MemoryLayout<SMCKeyData>.stride

        let kr = withUnsafeMutablePointer(to: &input) { inputPtr in
            withUnsafeMutablePointer(to: &output) { outputPtr in
                IOConnectCallStructMethod(
                    connection,
                    kernelIndex,
                    inputPtr,
                    inputSize,
                    outputPtr,
                    &outputSize
                )
            }
        }
        return kr == KERN_SUCCESS
    }
}
