import Foundation

enum TemperatureUnit: String, CaseIterable, Codable, Identifiable {
    case celsius
    case fahrenheit
    case both

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .celsius: return "Celsius (°C)"
        case .fahrenheit: return "Fahrenheit (°F)"
        case .both: return "Both (°C / °F)"
        }
    }

    func format(_ celsius: Double?) -> String {
        guard let celsius else { return "—" }
        let c = Int(celsius.rounded())
        let f = Int((celsius * 9 / 5 + 32).rounded())
        switch self {
        case .celsius: return "\(c)°C"
        case .fahrenheit: return "\(f)°F"
        case .both: return "\(c)°C / \(f)°F"
        }
    }
}

enum MenuBarLayout: String, CaseIterable, Codable, Identifiable {
    case compact
    case expanded

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compact: return "Compact"
        case .expanded: return "Expanded"
        }
    }
}

enum MenuBarModule: String, CaseIterable, Codable, Identifiable, Hashable {
    case cpu
    case gpu
    case memory
    case battery
    case network
    case storage

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .memory: return "Memory"
        case .battery: return "Battery"
        case .network: return "Network"
        case .storage: return "Storage"
        }
    }

    static let defaultEnabled: [MenuBarModule] = [.cpu]
}

enum RefreshRate: Double, CaseIterable, Codable, Identifiable {
    case halfSecond = 0.5
    case oneSecond = 1.0
    case twoSeconds = 2.0
    case fiveSeconds = 5.0

    var id: Double { rawValue }

    var displayName: String {
        switch self {
        case .halfSecond: return "0.5s"
        case .oneSecond: return "1s"
        case .twoSeconds: return "2s"
        case .fiveSeconds: return "5s"
        }
    }
}

enum MemoryPressureLevel: String, Codable {
    case normal
    case warning
    case critical
    case unknown

    var displayName: String {
        switch self {
        case .normal: return "Low"
        case .warning: return "Elevated"
        case .critical: return "High"
        case .unknown: return "—"
        }
    }
}

enum FanControlMode: String, CaseIterable, Codable, Identifiable {
    case automatic
    case maximum
    case manual
    case curve

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .automatic: return "Automatic"
        case .maximum: return "Maximum"
        case .manual: return "Manual"
        case .curve: return "Fan Curve"
        }
    }

    var detail: String {
        switch self {
        case .automatic: return "Let macOS manage fan speed"
        case .maximum: return "Run fans at maximum supported RPM"
        case .manual: return "Set a fixed fan speed"
        case .curve: return "Follow a temperature → RPM profile"
        }
    }
}

struct FanCurvePoint: Codable, Identifiable, Hashable, Equatable {
    var id: UUID
    var temperatureCelsius: Double
    var rpm: Double

    init(id: UUID = UUID(), temperatureCelsius: Double, rpm: Double) {
        self.id = id
        self.temperatureCelsius = temperatureCelsius
        self.rpm = rpm
    }
}

struct FanCurveProfile: Codable, Identifiable, Hashable, Equatable {
    var id: UUID
    var name: String
    var points: [FanCurvePoint]
    var isBuiltIn: Bool

    init(id: UUID = UUID(), name: String, points: [FanCurvePoint], isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.points = points.sorted { $0.temperatureCelsius < $1.temperatureCelsius }
        self.isBuiltIn = isBuiltIn
    }

    func rpm(for temperature: Double) -> Double {
        let sorted = points.sorted { $0.temperatureCelsius < $1.temperatureCelsius }
        guard let first = sorted.first else { return 0 }
        if temperature <= first.temperatureCelsius { return first.rpm }
        guard let last = sorted.last else { return first.rpm }
        if temperature >= last.temperatureCelsius { return last.rpm }

        for index in 0..<(sorted.count - 1) {
            let a = sorted[index]
            let b = sorted[index + 1]
            if temperature >= a.temperatureCelsius && temperature <= b.temperatureCelsius {
                let t = (temperature - a.temperatureCelsius) / (b.temperatureCelsius - a.temperatureCelsius)
                return a.rpm + (b.rpm - a.rpm) * t
            }
        }
        return last.rpm
    }

    static let builtIn: [FanCurveProfile] = [
        FanCurveProfile(
            name: "Silent",
            points: [
                FanCurvePoint(temperatureCelsius: 40, rpm: 1200),
                FanCurvePoint(temperatureCelsius: 60, rpm: 1800),
                FanCurvePoint(temperatureCelsius: 75, rpm: 2800),
                FanCurvePoint(temperatureCelsius: 90, rpm: 4500)
            ],
            isBuiltIn: true
        ),
        FanCurveProfile(
            name: "Balanced",
            points: [
                FanCurvePoint(temperatureCelsius: 40, rpm: 1500),
                FanCurvePoint(temperatureCelsius: 60, rpm: 2500),
                FanCurvePoint(temperatureCelsius: 75, rpm: 4000),
                FanCurvePoint(temperatureCelsius: 90, rpm: 6000)
            ],
            isBuiltIn: true
        ),
        FanCurveProfile(
            name: "Performance",
            points: [
                FanCurvePoint(temperatureCelsius: 35, rpm: 2000),
                FanCurvePoint(temperatureCelsius: 55, rpm: 3500),
                FanCurvePoint(temperatureCelsius: 70, rpm: 5000),
                FanCurvePoint(temperatureCelsius: 85, rpm: 6500)
            ],
            isBuiltIn: true
        ),
        FanCurveProfile(
            name: "Gaming",
            points: [
                FanCurvePoint(temperatureCelsius: 30, rpm: 2500),
                FanCurvePoint(temperatureCelsius: 50, rpm: 4000),
                FanCurvePoint(temperatureCelsius: 65, rpm: 5500),
                FanCurvePoint(temperatureCelsius: 80, rpm: 7000)
            ],
            isBuiltIn: true
        )
    ]
}
