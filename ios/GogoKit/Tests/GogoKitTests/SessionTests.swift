import XCTest
@testable import GogoKit

@MainActor
final class SessionTests: XCTestCase {
    func testAuthReKeysOnlyAtSortThree() {
        let mac = "F8:F2:F0:A0:3E:D5"
        let session = ScooterSession(mac: mac, writer: { _ in })

        // Set protocol to v1 by feeding a v0 version reply.
        let versionFrame = FrameCodec.pack(
            cmd: ScooterCommand.versionReply.rawValue,
            payload: [0x08, 0x01],
            mac: mac,
            version: 0
        )
        session.receive(versionFrame)
        XCTAssertEqual(session.protocolVersion, 0x0801)

        // Auth reply at sort 1 must NOT re-key.
        let sort1 = FrameCodec.pack(
            cmd: ScooterCommand.authReply.rawValue,
            payload: [0x00, 0x01, 0x11, 0x22, 0x33],
            mac: mac,
            version: 1,
            key: FrameCodec.defaultKey
        )
        session.receive(sort1)
        XCTAssertEqual(session.sessionKey, FrameCodec.defaultKey)

        // Auth reply at sort 3 must re-key.
        let sort3 = FrameCodec.pack(
            cmd: ScooterCommand.authReply.rawValue,
            payload: [0x00, 0x03, 0xAA, 0xBB, 0xCC],
            mac: mac,
            version: 1,
            key: FrameCodec.defaultKey
        )
        session.receive(sort3)
        XCTAssertEqual(session.sessionKey, [0xAA, 0xBB, 0xCC])
    }
}
