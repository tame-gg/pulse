import Foundation

@MainActor
final class FanController {
    static let shared = FanController()

    private init() {}

    func apply(
        mode: FanControlMode,
        manualRPM: Double,
        curve: FanCurveProfile?,
        temperature: Double?,
        capability: FanCapability,
        fans: [FanMetrics]
    ) {
        guard case .controllable(let minRPM, let maxRPM) = capability else {
            return
        }

        switch mode {
        case .automatic:
            setAutomatic(fans: fans)
        case .maximum:
            setTargets(rpm: maxRPM, fans: fans)
        case .manual:
            setTargets(rpm: clamp(manualRPM, min: minRPM, max: maxRPM), fans: fans)
        case .curve:
            let temp = temperature ?? 50
            let target = curve?.rpm(for: temp) ?? manualRPM
            setTargets(rpm: clamp(target, min: minRPM, max: maxRPM), fans: fans)
        }
    }

    private func setAutomatic(fans: [FanMetrics]) {
        for fan in fans {
            // Mode 0 typically restores SMC automatic control when writable.
            _ = SMCClient.shared.writeFPE2(key: "F\(fan.id)Md", value: 0)
        }
    }

    private func setTargets(rpm: Double, fans: [FanMetrics]) {
        for fan in fans {
            _ = SMCClient.shared.writeFPE2(key: "F\(fan.id)Md", value: 1)
            _ = SMCClient.shared.writeFPE2(key: "F\(fan.id)Tg", value: rpm)
        }
    }

    private func clamp(_ value: Double, min: Double, max: Double) -> Double {
        Swift.min(max, Swift.max(min, value))
    }
}
