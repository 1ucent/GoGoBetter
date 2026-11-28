import Foundation

/// Real-world remaining range for a stock **Phantomgogo A10**, derived from the
/// battery percentage and the active gear. Calibrated for a 264 lb rider on
/// flat ground (36 V · 10.4 Ah · 400 W). Other models will not match.
public enum A10RangeEstimator {
    public struct GearSpec: Sendable, Equatable {
        public let label: String
        public let displayCode: String
        public let topSpeedMPH: Double
        public let rangeMultiplier: Double
    }

    public struct Estimate: Sendable, Equatable {
        public let miles: Double
        public let gear: Gear
        public let modeLabel: String
        public let topSpeedMPH: Double
        public let batteryPercent: Double
        public let assumedWeightLB: Int
        public let lowBatteryWarning: Bool
        public let elevationGainMeters: Double
    }

    public static let baseRangeMiles = 10.0
    public static let assumedWeightLB = 264
    public static let lowBatteryThresholdPercent = 25.0
    public static let lowBatterySagMultiplier = 0.85

    public static func spec(for gear: Gear) -> GearSpec {
        switch gear {
        case .low:
            return GearSpec(label: "Walk Mode", displayCode: "L", topSpeedMPH: 3.0, rangeMultiplier: 1.65)
        case .medium:
            return GearSpec(label: "Medium", displayCode: "M", topSpeedMPH: 9.0, rangeMultiplier: 1.25)
        case .high:
            return GearSpec(label: "Sport", displayCode: "H", topSpeedMPH: 15.5, rangeMultiplier: 1.00)
        }
    }

    /// `raw = (battery/100) * 10 * multiplier`, times 0.85 when the battery is at
    /// or below 25%, and scaled down by the climb penalty. Result is rounded to
    /// two decimals.
    ///
    /// Hills: climbing costs energy. With ~146 kg of total mass and ~75%
    /// drivetrain efficiency, every 100 m of climb eats roughly 11% of the
    /// 374.4 Wh battery, so `miles *= 1 - climbMeters * 0.0011`.
    public static func estimate(
        batteryPercent: Double,
        gear: Gear,
        elevationGainMeters: Double = 0
    ) -> Estimate {
        let clamped = min(100, max(0, batteryPercent))
        let spec = spec(for: gear)

        var miles = (clamped / 100.0) * baseRangeMiles * spec.rangeMultiplier
        let climb = max(0, elevationGainMeters)
        miles *= max(0, 1.0 - climb * 0.0011)

        let lowBattery = clamped <= lowBatteryThresholdPercent
        if lowBattery {
            miles *= lowBatterySagMultiplier
        }

        return Estimate(
            miles: (miles * 100).rounded() / 100,
            gear: gear,
            modeLabel: spec.label,
            topSpeedMPH: spec.topSpeedMPH,
            batteryPercent: clamped,
            assumedWeightLB: assumedWeightLB,
            lowBatteryWarning: lowBattery,
            elevationGainMeters: climb
        )
    }
}
