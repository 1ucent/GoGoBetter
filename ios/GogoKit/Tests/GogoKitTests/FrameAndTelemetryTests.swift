import XCTest
@testable import GogoKit

final class FrameCodecTests: XCTestCase {
    private let mac = "A4:C1:38:12:34:56"

    func testMacHeader() {
        XCTAssertEqual(FrameCodec.macHeader(mac), 0xD2)
        XCTAssertEqual(FrameCodec.macBytes(mac).count, 6)
    }

    func testV0VersionFrame() {
        XCTAssertEqual(
            FrameCodec.pack(cmd: ScooterCommand.version.rawValue, mac: mac, version: 0),
            [0x55, 0x0C, 0x00, 0xA6]
        )
    }

    func testV0ParamsRoundTrip() {
        let frame = FrameCodec.pack(cmd: ScooterCommand.params.rawValue, payload: [0x01], mac: mac, version: 0)
        XCTAssertEqual(frame, [0x55, 0x37, 0x01, 0x01, 0x9D])
        let decoded = FrameCodec.unpack(frame, mac: mac, version: 0)
        XCTAssertEqual(decoded?.cmd, 0x37)
        XCTAssertEqual(decoded?.payload, [0x01])
    }

    func testV1RoundTripWithFixedRandom() {
        let frame = FrameCodec.pack(cmd: 0x37, payload: [0x01], mac: mac, version: 1, random: 0x00)
        XCTAssertEqual(frame, [0xD2, 0x37, 0x02, 0x01, 0x00, 0x14])
        let decoded = FrameCodec.unpack(frame, mac: mac, version: 1)
        XCTAssertEqual(decoded?.cmd, 0x37)
        XCTAssertEqual(decoded?.payload, [0x01])
    }

    func testV1SessionKeyIsRequired() {
        let key: [UInt8] = [0x11, 0x22, 0x33]
        let frame = FrameCodec.pack(cmd: 0x02, payload: [1, 2, 3], mac: mac, version: 1, key: key, random: 0x00)
        XCTAssertNotNil(FrameCodec.unpack(frame, mac: mac, version: 1, key: key))
        XCTAssertNil(FrameCodec.unpack(frame, mac: mac, version: 1))
    }

    func testStreamDecoderHandlesSplitChunksAndJunk() {
        let decoder = FrameStreamDecoder(mac: mac)
        let first = FrameCodec.pack(cmd: 0x37, payload: [1], mac: mac, version: 0)
        var frames = decoder.append([0x00, 0xFF] + Array(first.prefix(2)))
        XCTAssertTrue(frames.isEmpty)
        frames = decoder.append(Array(first.dropFirst(2)))
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames.first?.cmd, 0x37)
    }
}

final class TelemetryDecoderTests: XCTestCase {
    func testGroup1() {
        let payload: [UInt8] = [1] + (1...34).map { UInt8($0) }
        let event = TelemetryDecoder().event(cmd: 0x38, payload: payload)
        guard case .telemetry(let update) = event else { return XCTFail("expected telemetry") }
        XCTAssertEqual(update.odometerKilometers, 16_909_060)
        XCTAssertEqual(update.rideTimeSeconds, 84_281_096)
        XCTAssertEqual(update.batteryPercent, 21)
        XCTAssertEqual(update.rangeKilometers, 5655)
        XCTAssertEqual(update.speedKph, 8225)
    }

    func testGroup2() {
        let payload: [UInt8] = [2, 1, 3, 0, 2, 1, 4, 1, 0, 1, 1]
        let event = TelemetryDecoder(protocolVersion: 1).event(cmd: 0x38, payload: payload)
        guard case .telemetry(let update) = event else { return XCTFail("expected telemetry") }
        XCTAssertEqual(update.headlightOn, true)
        XCTAssertEqual(update.scooterUnit, .metric)
        XCTAssertEqual(update.gear, .medium)
        XCTAssertEqual(update.isLocked, true)
        XCTAssertEqual(update.zeroStartEnabled, false)
        XCTAssertEqual(update.cruiseOn, false)
        XCTAssertEqual(update.regen, .medium)
        XCTAssertEqual(update.moodLightOn, true)
    }

    func testFirmwareAndFault() {
        let firmware = TelemetryDecoder().event(
            cmd: 0x05,
            payload: [0x47, 0x4F, 0x47, 0, 1, 2, 3, 1, 0x2C]
        )
        guard case .firmware(let info) = firmware else { return XCTFail("expected firmware") }
        XCTAssertEqual(info.meterModeCode, "GOG")
        XCTAssertEqual(info.meterVersion, "V1.2.3")
        XCTAssertEqual(info.meterVersionCode, 300)

        let fault = TelemetryDecoder().event(cmd: 0x08, payload: [0x00, 0x1B])
        guard case .fault(let code) = fault else { return XCTFail("expected fault") }
        XCTAssertEqual(code, "1B")
    }

    func testHistoryRecords() {
        let payload: [UInt8] = [0, 0, 0, 9, 0, 10, 0, 20, 1, 0, 5]
        let event = TelemetryDecoder().event(cmd: 0x64, payload: payload)
        guard case .historyBatch(let date, let trips) = event else { return XCTFail("expected history") }
        XCTAssertEqual(date, 9)
        XCTAssertEqual(trips.count, 1)
        XCTAssertEqual(trips[0].ridingSeconds, 10)
        XCTAssertEqual(trips[0].maxSpeedKph, 20)
        XCTAssertEqual(trips[0].mileageKilometers, 5)
    }
}
