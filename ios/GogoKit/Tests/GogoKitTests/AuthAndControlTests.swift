import XCTest
@testable import GogoKit

final class AuthAndControlTests: XCTestCase {
    func testAuthTableShape() {
        XCTAssertEqual(AuthChallenge.table.count, 256)
        XCTAssertEqual(AuthChallenge.table.first, 0xF5)
        XCTAssertEqual(AuthChallenge.table.last, 0x31)
    }

    func testAuthPayloadLayout() {
        let v0 = AuthChallenge.payload(version: 0, sort: 1, indices: [0, 1, 2])
        XCTAssertEqual(v0, [0x00, 0xF5, 0x01, 0x8E, 0x02, 0xD1])

        let v1 = AuthChallenge.payload(version: 1, sort: 2, indices: [0, 1, 2])
        XCTAssertEqual(v1, [0x02, 0x00, 0xF5, 0x01, 0x8E, 0x02, 0xD1])
    }

    func testAuthReplyInterpretation() {
        let ok = AuthChallenge.interpretReply([0, 3, 0x11, 0x22, 0x33])
        XCTAssertTrue(ok.ok)
        XCTAssertEqual(ok.sort, 3)
        XCTAssertEqual(ok.sessionKey, [0x11, 0x22, 0x33])

        XCTAssertFalse(AuthChallenge.interpretReply([1]).ok)
        XCTAssertNil(AuthChallenge.interpretReply([0]).sessionKey)
    }

    func testSpeedLimitBuildsPerGearPayload() {
        XCTAssertEqual(ControlCommand.speedLimit(gear: .medium, kmh: 12).payload, [3, 2, 12])
        XCTAssertEqual(ControlCommand.speedLimit(gear: .low, kmh: 3).payload, [3, 1, 3])
        XCTAssertEqual(ControlCommand.speedLimit(gear: .high, kmh: 40).payload, [3, 3, 40])
        XCTAssertEqual(ControlCommand.autoPowerOff(true).payload, [13, 0, 1])
        XCTAssertEqual(ControlCommand.autoPowerOff(false).payload, [13, 0, 0])
    }

    func testControlPayloads() {
        XCTAssertEqual(ControlCommand.lock(true).payload, [6, 0, 1])
        XCTAssertEqual(ControlCommand.lock(false).payload, [6, 0, 0])
        XCTAssertEqual(ControlCommand.gear(.high).payload, [5, 0, 3])
        XCTAssertEqual(ControlCommand.headlight(true).payload, [1, 0, 1])
        XCTAssertEqual(ControlCommand.zeroStart(true).payload, [8, 0, 0])
        XCTAssertEqual(ControlCommand.unit(.imperial).payload, [4, 0, 1])
        XCTAssertEqual(ControlCommand.regen(.high, protocolVersion: 1).payload, [10, 0, 2])
        XCTAssertEqual(ControlCommand.regen(.high, protocolVersion: 0).payload, [10, 0, 3])
    }

    func testUnitsAndGearCycle() {
        XCTAssertEqual(UnitSystem.imperial.distance(fromKilometers: 100), 62.1371, accuracy: 0.0001)
        XCTAssertEqual(UnitSystem.metric.distance(fromKilometers: 100), 100, accuracy: 0.0001)
        XCTAssertEqual(UnitSystem.imperial.controlValue, 1)
        XCTAssertEqual(Gear.low.cycle, .medium)
        XCTAssertEqual(Gear.medium.cycle, .high)
        XCTAssertEqual(Gear.high.cycle, .low)
    }
}
