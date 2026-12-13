import XCTest
@testable import GogoKit

/// Hardware-safety guardrails: only known items can be written, and only inside
/// their hard bounds.
final class ControlBoundsTests: XCTestCase {
    func testGearOnlyAcceptsOneToThree() {
        XCTAssertNoThrow(try ControlCommand.build(item: .gear, value: 1))
        XCTAssertNoThrow(try ControlCommand.build(item: .gear, value: 3))
        XCTAssertThrowsError(try ControlCommand.build(item: .gear, value: 0))
        XCTAssertThrowsError(try ControlCommand.build(item: .gear, value: 4))
    }

    func testBooleanItemsOnlyAcceptZeroOrOne() {
        for item in [ControlItem.lock, .headLamp, .cruise, .moodLight, .zeroStart, .unit] {
            XCTAssertNoThrow(try ControlCommand.build(item: item, value: 0))
            XCTAssertNoThrow(try ControlCommand.build(item: item, value: 1))
            XCTAssertThrowsError(try ControlCommand.build(item: item, value: 2))
        }
    }

    func testRegenIsBoundedToThreeLevels() {
        XCTAssertNoThrow(try ControlCommand.build(item: .energyRecovery, value: 2))
        XCTAssertThrowsError(try ControlCommand.build(item: .energyRecovery, value: 3))
    }

    func testUnimplementedItemsAreRefused() {
        XCTAssertThrowsError(try ControlCommand.build(item: .factoryReset, value: 1))
        XCTAssertThrowsError(try ControlCommand.build(item: .instruction, value: 1))
        XCTAssertThrowsError(try ControlCommand.build(item: .joystickDemo, value: 1))
    }
}
