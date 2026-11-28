import Foundation

/// GOGO scooters advertise a name the vendor app recognises: it contains one of
/// `LQ-`, `Hi-` or `megawheels-`, followed by a 2-character model code and a
/// version character (e.g. `megawheels-A12-…`). Mirrors `BleSearchVM.findDevice`.
public enum ScooterName {
    public static let vendorPrefixes = ["LQ-", "Hi-", "megawheels-"]

    public struct Advertisement: Sendable, Equatable {
        public let rawName: String
        public let vendorPrefix: String
        public let modelCode: String?
        public let version: String?
    }

    /// True when the advertised name looks like a GOGO scooter.
    public static func isGogoScooter(_ name: String) -> Bool {
        let lower = name.lowercased()
        guard !lower.isEmpty else { return false }
        return vendorPrefixes.contains { lower.contains($0.lowercased()) }
    }

    /// Parses `<prefix>-<code><version>…` into its parts; nil when it is not a
    /// vendor scooter name.
    public static func parse(_ name: String) -> Advertisement? {
        guard isGogoScooter(name) else { return nil }

        let lower = name.lowercased()
        let prefix = vendorPrefixes.first { lower.contains($0.lowercased()) } ?? ""
        let components = name.split(separator: "-")

        guard components.count >= 2 else {
            return Advertisement(rawName: name, vendorPrefix: prefix, modelCode: nil, version: nil)
        }

        let segment = String(components[1])
        let modelCode = String(segment.prefix(2))
        let version = segment.count > 2
            ? String(segment[segment.index(segment.startIndex, offsetBy: 2)])
            : nil

        return Advertisement(
            rawName: name,
            vendorPrefix: prefix,
            modelCode: modelCode.isEmpty ? nil : modelCode,
            version: version
        )
    }
}
