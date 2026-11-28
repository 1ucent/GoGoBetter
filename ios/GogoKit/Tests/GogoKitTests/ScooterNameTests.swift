import XCTest
@testable import GogoKit

final class ScooterNameTests: XCTestCase {
    func testDetectsVendorPrefixes() {
        XCTAssertTrue(ScooterName.isGogoScooter("megawheels-A12-1234"))
        XCTAssertTrue(ScooterName.isGogoScooter("LQ-A101-AB"))
        XCTAssertTrue(ScooterName.isGogoScooter("hi-A5"))
        XCTAssertTrue(ScooterName.isGogoScooter("MEGAWHEELS-x"))
        XCTAssertFalse(ScooterName.isGogoScooter("AirPods Pro"))
        XCTAssertFalse(ScooterName.isGogoScooter(""))
    }

    func testParsesModelAndVersion() {
        let ad = ScooterName.parse("megawheels-A12-1234")
        XCTAssertEqual(ad?.vendorPrefix, "megawheels-")
        XCTAssertEqual(ad?.modelCode, "A1")
        XCTAssertEqual(ad?.version, "2")
    }

    func testParsesLQName() {
        let ad = ScooterName.parse("LQ-A101-ABCDEF")
        XCTAssertEqual(ad?.modelCode, "A1")
        XCTAssertEqual(ad?.version, "0")
    }

    func testNonScooterReturnsNil() {
        XCTAssertNil(ScooterName.parse("JBL Flip 5"))
        XCTAssertNil(ScooterName.parse(""))
    }
}
