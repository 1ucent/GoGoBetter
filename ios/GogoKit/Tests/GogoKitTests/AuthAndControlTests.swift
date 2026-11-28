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

    func testSpeedLimitIsRefused() {
        XCTAssertThrowsError(try ControlCommand.build(item: .speedLimit, value: 25)) { error in
            guard case ScooterError.notImplemented = error else {
                return XCTFail("expected notImplemented, got \(error)")
            }
        }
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
