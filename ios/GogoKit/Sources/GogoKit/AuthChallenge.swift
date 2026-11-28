import Foundation

/// The scooter's challenge/response table, lifted verbatim from the official
/// app (`res/raw/authentication.txt`). The scooter asks for three random
/// indices and expects the matching bytes back.
public enum AuthChallenge {
    public static let tableHex = """
    f5 8e d1 99 36 25 c5 46 48 de 34 7f f8 5b 22 d2 13 57 81 d6 2d 63 86 a9 1f e2 e4 ad 69 07 d7 b2
    8d 17 13 7c fa e2 0c 51 b8 21 ea 54 72 63 cf 86 d9 4e b4 a4 8f 38 3f 7f 00 8f 6f 24 a6 0c da ce
    08 79 99 b8 e7 b0 9b c1 8e 75 47 63 1d 1e d4 86 30 39 a7 a4 be f9 68 1e 7f cc 2d c3 75 6c 4c 47
    6d 8a f4 f5 75 8f 84 d6 35 00 31 63 3e b8 04 3d f1 9d b2 62 ac 5c 26 27 62 7e c3 84 66 64 a2 66
    ab d2 01 42 1a 1e 2d a7 ea b0 e6 64 12 27 36 9f 08 49 22 72 0d 03 6f a7 1c d0 05 c9 6f 35 fd ff
    42 93 91 26 29 08 96 25 be 10 f3 bb f8 6c e7 fe c9 00 84 28 d6 8d f6 c3 6d ae 89 e6 b4 fd 6b e5
    3d 0a 4f 00 e8 af f1 5b d7 58 6d 2c df 0c 15 17 81 5d 2c 91 f7 db 5b 8f 45 75 7d e6 97 d7 65 96
    62 f9 e9 9c ef 1c 6a f2 fa c8 63 4e ef cf 64 67 4d f7 fa b0 57 a7 9d 36 eb ed c3 99 02 38 8f 31
    """

    public static let table: [UInt8] = tableHex
        .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" })
        .compactMap { UInt8($0, radix: 16) }

    /// Request payload for `CMD 0x02`.
    /// - Parameters:
    ///   - version: protocol version (v1+ adds the auth round counter in front)
    ///   - sort: 1-based round counter used by v1
    ///   - indices: optional fixed indices (tests); random when nil
    public static func payload(version: Int, sort: Int, indices: [Int]? = nil) -> [UInt8] {
        precondition(table.count == 256, "authentication table must hold 256 bytes")
        let picked: [Int] = indices ?? (0..<3).map { _ in Int.random(in: 0..<table.count) }
        var payload: [UInt8] = []
        if version > 0 { payload.append(UInt8(sort & 0xFF)) }
        for index in picked.prefix(3) {
            let clamped = index % table.count
            payload.append(UInt8(clamped))
            payload.append(table[clamped])
        }
        return payload
    }

    /// Interprets a `CMD 0x03` payload.
    /// - Returns: `nil` when the scooter refused; otherwise the echoed sort and
    ///   the three session bytes that re-key the v1 checksum.
    public static func interpretReply(_ payload: [UInt8]) -> (ok: Bool, sort: Int?, sessionKey: [UInt8]?) {
        guard let first = payload.first else { return (false, nil, nil) }
        // The controller reports success as 0 (see CommonMeterProcessor.process).
        let ok = first == 0
        guard payload.count >= 2 else { return (ok, nil, nil) }
        let sort = Int(payload[1])
        let sessionKey = payload.count >= 5 ? Array(payload[2..<5]) : nil
        return (ok, sort, sessionKey)
    }
}
