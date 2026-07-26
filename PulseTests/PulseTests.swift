import XCTest
@testable import Pulse

final class FanCurveTests: XCTestCase {
    func testInterpolationBetweenPoints() {
        let profile = FanCurveProfile(
            name: "Test",
            points: [
                FanCurvePoint(temperatureCelsius: 40, rpm: 1000),
                FanCurvePoint(temperatureCelsius: 60, rpm: 3000)
            ]
        )
        XCTAssertEqual(profile.rpm(for: 50), 2000, accuracy: 0.1)
        XCTAssertEqual(profile.rpm(for: 30), 1000, accuracy: 0.1)
        XCTAssertEqual(profile.rpm(for: 80), 3000, accuracy: 0.1)
    }

    func testBuiltInProfilesExist() {
        XCTAssertEqual(FanCurveProfile.builtIn.count, 4)
        XCTAssertTrue(FanCurveProfile.builtIn.contains { $0.name == "Balanced" })
    }
}

final class CPUTemperatureStabilityTests: XCTestCase {
    func testCPUTemperatureRemainsAvailableAcrossSamples() async throws {
        // Prime CPU usage counters, then sample repeatedly.
        _ = CPUSensor.sample()
        try await Task.sleep(nanoseconds: 200_000_000)

        var seen: [Double] = []
        for _ in 0..<5 {
            let sample = CPUSensor.sample()
            if let temp = sample.temperatureCelsius {
                seen.append(temp)
                XCTAssertGreaterThan(temp, 0)
                XCTAssertLessThan(temp, 120)
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }

        XCTAssertFalse(seen.isEmpty, "Expected at least one valid CPU temperature reading")
        // After the first valid reading, subsequent samples must not clear to nil.
        _ = CPUSensor.sample()
        try await Task.sleep(nanoseconds: 300_000_000)
        let later = CPUSensor.sample()
        XCTAssertNotNil(later.temperatureCelsius, "CPU temperature must not disappear after polling")
    }
}

final class TemperatureUnitTests: XCTestCase {
    func testCelsiusFormatting() {
        XCTAssertEqual(TemperatureUnit.celsius.format(58), "58°C")
    }

    func testFahrenheitFormatting() {
        XCTAssertEqual(TemperatureUnit.fahrenheit.format(58), "136°F")
    }

    func testBothFormatting() {
        XCTAssertEqual(TemperatureUnit.both.format(58), "58°C / 136°F")
    }

    func testNilFormatting() {
        XCTAssertEqual(TemperatureUnit.celsius.format(nil), "—")
    }
}

final class ArchitectureGateTests: XCTestCase {
    func testAppleSiliconOnThisHost() {
        #if arch(arm64)
        XCTAssertTrue(ArchitectureGate.isAppleSilicon)
        #else
        XCTAssertFalse(ArchitectureGate.isAppleSilicon)
        #endif
    }

    func testChipNameNotEmpty() {
        XCTAssertFalse(ArchitectureGate.chipName.isEmpty)
    }
}

final class FormattersTests: XCTestCase {
    func testPercent() {
        XCTAssertEqual(Formatters.percent(24.4), "24%")
        XCTAssertEqual(Formatters.percent(nil), "—")
    }

    func testRPM() {
        XCTAssertEqual(Formatters.rpm(2100), "2100 RPM")
    }
}

final class MenuBarTextBuilderTests: XCTestCase {
    @MainActor
    func testCompactCPULineIncludesTemperature() {
        let settings = AppSettings.shared
        settings.menuBarLayout = .compact
        settings.temperatureUnit = .celsius
        settings.enabledModules = [.cpu]

        var snapshot = SystemSnapshot()
        snapshot.cpu.temperatureCelsius = 58
        snapshot.fans = [
            FanMetrics(id: 0, name: "Fan 1", currentRPM: 2100, minRPM: 1000, maxRPM: 6000, targetRPM: nil, isControllable: false)
        ]

        let text = MenuBarTextBuilder.build(snapshot: snapshot, settings: settings)
        XCTAssertTrue(text.contains("58°C"))
        XCTAssertTrue(text.contains("2100 RPM"))
    }
}
