import Foundation

/// Framing for the scooter link.
///
/// v0 (protocol version 0):  `55 | cmd | len | payload | ~xor(all previous)`
/// v1 (protocol version > 0):
///   `head | (cmd - r) | (len + 1) | payload | r | ~(k2 ^ ((xor(all) ^ k0) ^ k1))`
///   `head = ~xor(6 mac bytes)`, `r` is a fresh random 0...254 per frame and
///   `k0...k2` become the three bytes returned by the authentication reply.
public enum FrameCodec {
    public static let v0Header: UInt8 = 0x55
    public static let defaultKey: [UInt8] = [0x0A, 0x0B, 0x0C]

    // MARK: Helpers

    public static func macBytes(_ mac: String) -> [UInt8] {
        let hex = mac.replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespaces)
        var out: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            if let byte = UInt8(hex[index..<next], radix: 16) { out.append(byte) }
            index = next
        }
        return out
    }

    public static func macHeader(_ mac: String) -> UInt8 {
        macBytes(mac).reduce(UInt8(0), ^) ^ 0xFF
    }

    static func xor(_ bytes: ArraySlice<UInt8>) -> UInt8 {
        bytes.reduce(UInt8(0), ^)
    }

    // MARK: Pack

    public static func pack(
        cmd: UInt8,
        payload: [UInt8] = [],
        mac: String,
        version: Int,
        key: [UInt8] = FrameCodec.defaultKey,
        random: UInt8? = nil
    ) -> [UInt8] {
        if version <= 0 {
            var frame: [UInt8] = [v0Header, cmd, UInt8(payload.count)] + payload
            frame.append(xor(frame[0...]) ^ 0xFF)
            return frame
        }
        let r: UInt8 = random ?? UInt8.random(in: 0...254)
        var frame: [UInt8] = [
            macHeader(mac),
            cmd &- r,
            UInt8(payload.count + 1)
        ] + payload + [r]
        let mixed = key[2] ^ ((xor(frame[0...]) ^ key[0]) ^ key[1])
        frame.append(mixed ^ 0xFF)
        return frame
    }

    // MARK: Unpack

    public static func unpack(
        _ bytes: [UInt8],
        mac: String,
        version: Int,
        key: [UInt8] = FrameCodec.defaultKey
    ) -> (cmd: UInt8, payload: [UInt8])? {
        if version > 0 {
            guard bytes.count >= 5 else { return nil }
            guard bytes[0] == macHeader(mac) else { return nil }
            guard Int(bytes[2]) == bytes.count - 4 else { return nil }
            let expected = (key[2] ^ ((xor(bytes[0..<(bytes.count - 1)]) ^ key[0]) ^ key[1])) ^ 0xFF
            guard bytes[bytes.count - 1] == expected else { return nil }
            let length = Int(bytes[2]) - 1
            guard length >= 0, bytes.count >= 3 + length else { return nil }
            let cmd = bytes[1] &+ bytes[bytes.count - 2]
            return (cmd, Array(bytes[3..<(3 + length)]))
        }
        guard bytes.count >= 4 else { return nil }
        guard bytes[0] == v0Header else { return nil }
        let length = Int(bytes[2])
        guard length == bytes.count - 4 else { return nil }
        guard bytes[bytes.count - 1] == (xor(bytes[0..<(bytes.count - 1)]) ^ 0xFF) else { return nil }
        return (bytes[1], Array(bytes[3..<(3 + length)]))
    }
}

/// Buffers notification chunks and emits complete frames, resynchronising on junk bytes.
public final class FrameStreamDecoder {
    private var buffer: [UInt8] = []
    private let mac: String
    public private(set) var version: Int
    public private(set) var key: [UInt8]

    public init(mac: String, version: Int = 0, key: [UInt8] = FrameCodec.defaultKey) {
        self.mac = mac
        self.version = version
        self.key = key
    }

    public func setSession(version: Int, key: [UInt8]) {
        self.version = version
        self.key = key
    }

    public func reset(version: Int = 0) {
        buffer.removeAll(keepingCapacity: true)
        self.version = version
        self.key = FrameCodec.defaultKey
    }

    public func append(_ chunk: [UInt8]) -> [(cmd: UInt8, payload: [UInt8])] {
        buffer.append(contentsOf: chunk)
        var frames: [(cmd: UInt8, payload: [UInt8])] = []

        while !buffer.isEmpty {
            let isV1 = version > 0 && buffer[0] == FrameCodec.macHeader(mac)
            let isV0 = !isV1 && buffer[0] == FrameCodec.v0Header
            guard isV1 || isV0 else {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= 3 else { break }
            let total = Int(buffer[2]) + 4
            guard total >= (isV1 ? 5 : 4) else {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= total else { break }
            let candidate = Array(buffer[0..<total])
            if let frame = FrameCodec.unpack(candidate, mac: mac, version: isV1 ? version : 0, key: key) {
                frames.append(frame)
                buffer.removeFirst(total)
            } else {
                buffer.removeFirst()
            }
        }
        return frames
    }
}
