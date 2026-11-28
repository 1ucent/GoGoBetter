import XCTest
@testable import GogoKit

final class A10RangeEstimatorTests: XCTestCase {
    func testFullBatterySportRange() {
        let estimate = A10RangeEstimator.estimate(batteryPercent: 100, gear: .high)
        XCTAssertEqual(estimate.miles, 10.0, accuracy: 0.001)
        XCTAssertFalse(estimate.lowBatteryWarning)
        XCTAssertEqual(estimate.modeLabel, "Sport")
        XCTAssertEqual(estimate.topSpeedMPH, 15.5, accuracy: 0.001)
    }

    func testGearMultipliers() {
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 100, gear: .low).miles, 16.5, accuracy: 0.001)
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 100, gear: .medium).miles, 12.5, accuracy: 0.001)
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 100, gear: .high).miles, 10.0, accuracy: 0.001)
    }

    func testLowBatterySagApplies() {
        // 20% * 10mi * 1.00 * 0.85 = 1.70
        let estimate = A10RangeEstimator.estimate(batteryPercent: 20, gear: .high)
        XCTAssertEqual(estimate.miles, 1.70, accuracy: 0.001)
        XCTAssertTrue(estimate.lowBatteryWarning)
    }

    func testThresholdIsInclusiveAt25() {
        // Exactly 25% is still "low": 25/100 * 10 * 1.25 * 0.85 = 2.65625 -> 2.66
        let estimate = A10RangeEstimator.estimate(batteryPercent: 25, gear: .medium)
        XCTAssertTrue(estimate.lowBatteryWarning)
        XCTAssertEqual(estimate.miles, 2.66, accuracy: 0.001)
    }

    func testBatteryIsClamped() {
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 130, gear: .high).miles, 10.0, accuracy: 0.001)
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: -20, gear: .high).miles, 0.0, accuracy: 0.001)
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 130, gear: .high).batteryPercent, 100)
    }

    func testAssumedWeight() {
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 50, gear: .high).assumedWeightLB, 264)
    }

    func testMidRangeValue() {
        // 50% * 10 * 1.25 (Medium) = 6.25
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 50, gear: .medium).miles, 6.25, accuracy: 0.001)
    }

    func testHillsReduceRange() {
        // 100% Sport with 100 m of climb: 10.0 * (1 - 0.11) = 8.9
        let estimate = A10RangeEstimator.estimate(batteryPercent: 100, gear: .high, elevationGainMeters: 100)
        XCTAssertEqual(estimate.miles, 8.9, accuracy: 0.001)
        XCTAssertEqual(estimate.elevationGainMeters, 100)

        // No climb keeps the base value.
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 100, gear: .high).miles, 10.0, accuracy: 0.001)
        XCTAssertEqual(A10RangeEstimator.estimate(batteryPercent: 100, gear: .high).elevationGainMeters, 0)
    }
}
