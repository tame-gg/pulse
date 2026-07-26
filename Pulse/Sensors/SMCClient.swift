import Foundation
import Darwin
import IOKit

/// Thin wrapper around Apple SMC via IOKit. On Apple Silicon, a subset of
/// thermal and fan keys remain readable; write support is hardware-dependent.
final class SMCClient: @unchecked Sendable {
    static let shared = SMCClient()

    private var connection: io_connect_t = 0
    private let lock = NSLock()

    private init() {
        open()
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
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }

        let result = IOServiceOpen(service, mach_task_self_, 0, &connection)
        return result == KERN_SUCCESS
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
    }

    func readTemperature(key: String) -> Double? {
        guard let data = read(key: key), data.count >= 2 else { return nil }
        let raw = (Int(data[0]) << 8) | Int(data[1])
        return Double(raw) / 256.0
    }

    func readFPE2(key: String) -> Double? {
        guard let data = read(key: key), data.count >= 2 else { return nil }
        let raw = (UInt16(data[0]) << 8) | UInt16(data[1])
        return Double(raw) / 4.0
    }

    func readUInt16(key: String) -> UInt16? {
        guard let data = read(key: key), data.count >= 2 else { return nil }
        return (UInt16(data[0]) << 8) | UInt16(data[1])
    }

    func readUInt8(key: String) -> UInt8? {
        guard let data = read(key: key), !data.isEmpty else { return nil }
        return data[0]
    }

    func writeFPE2(key: String, value: Double) -> Bool {
        let scaled = UInt16(max(0, value) * 4)
        let bytes: [UInt8] = [
            UInt8((scaled >> 8) & 0xFF),
            UInt8(scaled & 0xFF)
        ]
        return write(key: key, bytes: bytes)
    }

    // MARK: - Low level

    private struct SMCKeyData_vers_t {
        var major: UInt8 = 0
        var minor: UInt8 = 0
        var build: UInt8 = 0
        var reserved: [UInt8] = [0, 0]
        var release: UInt16 = 0
    }

    private struct SMCKeyData_pLimitData_t {
        var version: UInt16 = 0
        var length: UInt16 = 0
        var cpuPLimit: UInt32 = 0
        var gpuPLimit: UInt32 = 0
        var memPLimit: UInt32 = 0
    }

    private struct SMCKeyData_keyInfo_t {
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
    }

    private struct SMCKeyData_t {
        var key: UInt32 = 0
        var vers: SMCKeyData_vers_t = .init()
        var pLimitData: SMCKeyData_pLimitData_t = .init()
        var keyInfo: SMCKeyData_keyInfo_t = .init()
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) =
            (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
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

    private func keyInfo(for key: String) -> SMCKeyData_keyInfo_t? {
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0 else { return nil }

        var input = SMCKeyData_t()
        var output = SMCKeyData_t()
        input.key = fourCharCode(key)
        input.data8 = keyInfoCommand

        let inputSize = MemoryLayout<SMCKeyData_t>.stride
        var outputSize = MemoryLayout<SMCKeyData_t>.stride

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
        return output.keyInfo
    }

    private func read(key: String) -> [UInt8]? {
        guard let info = keyInfo(for: key) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0 else { return nil }

        var input = SMCKeyData_t()
        var output = SMCKeyData_t()
        input.key = fourCharCode(key)
        input.keyInfo.dataSize = info.dataSize
        input.data8 = readCommand

        let inputSize = MemoryLayout<SMCKeyData_t>.stride
        var outputSize = MemoryLayout<SMCKeyData_t>.stride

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
        return Array(all.prefix(size))
    }

    private func write(key: String, bytes: [UInt8]) -> Bool {
        guard let info = keyInfo(for: key) else { return false }
        lock.lock()
        defer { lock.unlock() }
        guard connection != 0 else { return false }

        var input = SMCKeyData_t()
        var output = SMCKeyData_t()
        input.key = fourCharCode(key)
        input.keyInfo.dataSize = info.dataSize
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

        let inputSize = MemoryLayout<SMCKeyData_t>.stride
        var outputSize = MemoryLayout<SMCKeyData_t>.stride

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
