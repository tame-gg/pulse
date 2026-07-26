import Foundation

enum Formatters {
    static func bytes(_ value: UInt64?) -> String {
        guard let value else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .memory)
    }

    static func bytesPair(used: UInt64?, total: UInt64?) -> String {
        "\(bytes(used)) / \(bytes(total))"
    }

    static func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))%"
    }

    static func ghz(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.2f GHz", value)
    }

    static func watts(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f W", value)
    }

    static func rpm(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded())) RPM"
    }

    static func rate(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: Int64(bytesPerSecond)) + "/s"
    }
}
