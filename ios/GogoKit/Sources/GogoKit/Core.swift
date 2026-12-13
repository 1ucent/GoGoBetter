import Foundation

// MARK: - Gear

/// Gear as reported by telemetry group 2 and written by control item 5.
public enum Gear: Int, CaseIterable, Sendable, Codable {
    case low = 1
    case medium = 2
    case high = 3

    public var label: String {
        switch self {
        case .low: return "L"
        case .medium: return "M"
        case .high: return "H"
        }
    }

    public var cycle: Gear {
        switch self {
        case .low: return .medium
        case .medium: return .high
        case .high: return .low
        }
    }
}

// MARK: - Units

/// The scooter stores its own unit (telemetry group 2, offset 3; 0 = km, 1 = mile)
/// and the app has an independent display preference (imperial is the default here).
public enum UnitSystem: String, CaseIterable, Sendable, Codable {
    case imperial
    case metric

    public var distanceSuffix: String { self == .imperial ? "mi" : "km" }

    public func distance(fromKilometers km: Double) -> Double {
        self == .imperial ? km * 0.621371 : km
    }

    public func speed(fromKilometersPerHour kph: Double) -> Double {
        self == .imperial ? kph * 0.621371 : kph
    }

    /// Value written to control item 4 (0 = km, 1 = mile).
    public var controlValue: UInt8 { self == .imperial ? 1 : 0 }

    public static func fromControlValue(_ value: UInt8) -> UnitSystem {
        value == 1 ? .imperial : .metric
    }
}

// MARK: - Regenerative braking

public enum RegenLevel: Int, CaseIterable, Sendable, Codable {
    case low = 0
    case medium = 1
    case high = 2

    public var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    /// The controller numbers energy recovery differently on protocol v0
    /// (`DeviceSettingAct` adds 1 to the index in that case).
    public func controlValue(protocolVersion: Int) -> UInt8 {
        UInt8(rawValue + (protocolVersion > 0 ? 0 : 1))
    }
}

// MARK: - Connection

public enum ConnectionState: Equatable, Sendable {
    case disconnected
    case scanning
    case connecting
    case connected
    case failed(String)

    public var isConnected: Bool { self == .connected }
}

// MARK: - Faults

/// `CMD 0x08` reports a single hex error code; the app also uploads it to
/// `POST bike/exception` and resolves text with `GET bike/exception?code=E..`.
public struct ScooterFault: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public let code: String
    public let date: Date
    public let detail: String?

    public init(id: UUID = UUID(), code: String, date: Date = Date(), detail: String? = nil) {
        self.id = id
        self.code = code
        self.date = date
        self.detail = detail
    }

    /// Human-readable code label, e.g. "E1B".
    public var label: String { "E\(code)" }

    /// Friendly explanation. The vendor resolves exact text from their backend,
    /// so we give practical next steps plus the raw code for support.
    public var summary: String {
        "The scooter's controller reported error \(label). Power it off for a few seconds and back on, check that the brake lever and throttle move freely, then ride gently. If \(label) keeps appearing, write the code down — it identifies the fault for support."
    }
}

// MARK: - Snapshot

/// Everything the dashboard and settings screen need, in scooter-native units.
public struct ScooterSnapshot: Equatable, Sendable {
    public var name: String
    public var batteryPercent: Int
    public var rangeKilometers: Double
    public var odometerKilometers: Double
    public var rideTimeSeconds: Int
    public var speedKph: Double
    public var gear: Gear
    public var isLocked: Bool
    public var headlightOn: Bool
    public var cruiseOn: Bool
    public var moodLightOn: Bool
    public var zeroStartEnabled: Bool
    public var regen: RegenLevel
    public var scooterUnit: UnitSystem
    public var faults: [ScooterFault]
    public var protocolVersion: Int
    public var speedLimitsKph: [Int]
    public var autoPowerOffEnabled: Bool

    public init(
        name: String = "My Scooter",
        batteryPercent: Int = 0,
        rangeKilometers: Double = 0,
        odometerKilometers: Double = 0,
        rideTimeSeconds: Int = 0,
        speedKph: Double = 0,
        gear: Gear = .medium,
        isLocked: Bool = true,
        headlightOn: Bool = false,
        cruiseOn: Bool = false,
        moodLightOn: Bool = false,
        zeroStartEnabled: Bool = false,
        regen: RegenLevel = .medium,
        scooterUnit: UnitSystem = .metric,
        faults: [ScooterFault] = [],
        protocolVersion: Int = 0,
        speedLimitsKph: [Int] = [3, 9, 14],
        autoPowerOffEnabled: Bool = false
    ) {
        self.name = name
        self.batteryPercent = batteryPercent
        self.rangeKilometers = rangeKilometers
        self.odometerKilometers = odometerKilometers
        self.rideTimeSeconds = rideTimeSeconds
        self.speedKph = speedKph
        self.gear = gear
        self.isLocked = isLocked
        self.headlightOn = headlightOn
        self.cruiseOn = cruiseOn
        self.moodLightOn = moodLightOn
        self.zeroStartEnabled = zeroStartEnabled
        self.regen = regen
        self.scooterUnit = scooterUnit
        self.faults = faults
        self.protocolVersion = protocolVersion
        self.speedLimitsKph = speedLimitsKph
        self.autoPowerOffEnabled = autoPowerOffEnabled
    }
}

// MARK: - Errors

public enum ScooterError: LocalizedError, Equatable {
    case notConnected
    case notImplemented(String)
    case protocolViolation(String)
    case rejected(item: UInt8)
    case timedOut(command: UInt8)
    case missingMAC
    case bluetoothUnavailable(String)
    case peripheralNotFound

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "The scooter is not connected."
        case .notImplemented(let what):
            return "\(what) is not implemented yet."
        case .protocolViolation(let why):
            return "Unexpected data from the scooter: \(why)"
        case .rejected(let item):
            return String(format: "The scooter rejected control item 0x%02X.", item)
        case .timedOut(let command):
            return String(format: "No reply to command 0x%02X.", command)
        case .missingMAC:
            return "This scooter uses encrypted (v1) framing, but its Bluetooth address wasn't available. The app reads the address from the scooter's advertisement — keep the scooter awake and nearby, or enter it under Settings → Advanced → Scooter MAC address."
        case .bluetoothUnavailable(let why):
            return "Bluetooth is unavailable: \(why)"
        case .peripheralNotFound:
            return "The scooter is not advertising right now. Wake it up and try again."
        }
    }
}
