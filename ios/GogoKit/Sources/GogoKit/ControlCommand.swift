import Foundation

/// `CMD 0x32` control items, as used by the official app.
///
/// Everything except `speedLimit` is implemented in this project. Speed limiting
/// is deliberately guarded (see `ControlCommand.build`), because the settings UI
/// exposes it as a disabled row with an explanatory notice.
public enum ControlItem: UInt8, Sendable, CaseIterable {
    case headLamp = 1
    case autoLockOnPowerOff = 2
    case speedLimit = 3
    case unit = 4
    case gear = 5
    case lock = 6
    case instruction = 7
    case zeroStart = 8
    case cruise = 9
    case energyRecovery = 10
    case moodLight = 11
    case factoryReset = 12
    case autoPowerOffTime = 13
    case joystickDemo = 15

    /// Items this build is allowed to write.
    public var isImplemented: Bool {
        switch self {
        case .factoryReset, .joystickDemo, .instruction:
            return false
        default:
            return true
        }
    }

    /// Hard bounds for every writable item — anything outside is rejected
    /// before it can reach the scooter's controller.
    public var allowedValues: ClosedRange<UInt16>? {
        switch self {
        case .headLamp, .lock, .zeroStart, .cruise, .moodLight, .unit, .autoPowerOffTime:
            return 0...1
        case .gear:
            return 1...3
        case .energyRecovery:
            return 0...2
        case .speedLimit:
            return 1...40
        case .autoLockOnPowerOff:
            return 0...255
        case .instruction, .factoryReset, .joystickDemo:
            return nil
        }
    }

    public var title: String {
        switch self {
        case .headLamp: return "Headlight"
        case .autoLockOnPowerOff: return "Auto-lock"
        case .speedLimit: return "Speed limit"
        case .unit: return "Units"
        case .gear: return "Gear"
        case .lock: return "Lock"
        case .instruction: return "Manual"
        case .zeroStart: return "Zero start"
        case .cruise: return "Cruise control"
        case .energyRecovery: return "Regenerative braking"
        case .moodLight: return "Mood light"
        case .factoryReset: return "Factory reset"
        case .autoPowerOffTime: return "Auto power-off"
        case .joystickDemo: return "Joystick demo"
        }
    }
}

/// One `CMD 0x32` write: `[item, valueHigh, valueLow]`, or a custom byte
/// payload for items whose wire format carries an extra selector byte (the
/// speed-limit item sends `[3, gear, km/h]`).
public struct ControlCommand: Sendable, Equatable {
    public let item: ControlItem
    public let value: UInt16
    private let customPayload: [UInt8]?

    public var payload: [UInt8] {
        customPayload ?? [item.rawValue, UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
    }

    /// Builds a command, refusing the items we intentionally do not implement
    /// and any value outside the item's hard bounds.
    public static func build(item: ControlItem, value: UInt16) throws -> ControlCommand {
        guard item.isImplemented else {
            throw ScooterError.notImplemented(item.title)
        }
        if let allowed = item.allowedValues, !allowed.contains(value) {
            throw ScooterError.protocolViolation(
                "\(item.title) value \(value) is outside \(allowed.lowerBound)...\(allowed.upperBound)"
            )
        }
        return ControlCommand(item: item, value: value, customPayload: nil)
    }

    /// A command with an explicit wire payload (bounded by the caller).
    public static func raw(item: ControlItem, payload: [UInt8]) -> ControlCommand {
        ControlCommand(item: item, value: 0, customPayload: payload)
    }

    private init(item: ControlItem, value: UInt16, customPayload: [UInt8]?) {
        self.item = item
        self.value = value
        self.customPayload = customPayload
    }

    // MARK: Convenience

    public static func lock(_ locked: Bool) -> ControlCommand {
        ControlCommand(item: .lock, value: locked ? 1 : 0, customPayload: nil)
    }

    public static func headlight(_ on: Bool) -> ControlCommand {
        ControlCommand(item: .headLamp, value: on ? 1 : 0, customPayload: nil)
    }

    public static func gear(_ gear: Gear) -> ControlCommand {
        ControlCommand(item: .gear, value: UInt16(gear.rawValue), customPayload: nil)
    }

    public static func unit(_ unit: UnitSystem) -> ControlCommand {
        ControlCommand(item: .unit, value: UInt16(unit.controlValue), customPayload: nil)
    }

    public static func zeroStart(_ enabled: Bool) -> ControlCommand {
        // The meter stores "zero start allowed" as 0.
        ControlCommand(item: .zeroStart, value: enabled ? 0 : 1, customPayload: nil)
    }

    public static func cruise(_ on: Bool) -> ControlCommand {
        ControlCommand(item: .cruise, value: on ? 1 : 0, customPayload: nil)
    }

    public static func moodLight(_ on: Bool) -> ControlCommand {
        ControlCommand(item: .moodLight, value: on ? 1 : 0, customPayload: nil)
    }

    public static func regen(_ level: RegenLevel, protocolVersion: Int) -> ControlCommand {
        ControlCommand(item: .energyRecovery, value: UInt16(level.controlValue(protocolVersion: protocolVersion)), customPayload: nil)
    }

    /// `[3, gear, km/h]` — per-gear speed limit (the controller stores one
    /// limit per gear; read back from telemetry group 3).
    public static func speedLimit(gear: Gear, kmh: Int) -> ControlCommand {
        let speed = UInt8(clamping: min(40, max(1, kmh)))
        return .raw(item: .speedLimit, payload: [ControlItem.speedLimit.rawValue, UInt8(gear.rawValue), speed])
    }

    /// `[13, 0/1]` — auto power-off on/off (the exact timeout is firmware-defined).
    public static func autoPowerOff(_ on: Bool) -> ControlCommand {
        ControlCommand(item: .autoPowerOffTime, value: on ? 1 : 0, customPayload: nil)
    }
}

// MARK: - Speed limit (not implemented)

/// The scooter accepts `[3, 0x01, speed]` per gear, but the official app keeps
/// that behind a model-specific dialog and the protocol notes are incomplete.
/// The type exists so the UI can present it as disabled instead of hiding it.
public struct SpeedLimitSetting: Sendable, Equatable {
    public var gear: Gear
    public var limitKph: Int

    public static let speedLimitIsSupported = false

    public init(gear: Gear, limitKph: Int) {
        self.gear = gear
        self.limitKph = limitKph
    }

    public var notice: String {
        "Speed limiting is not implemented in this build. The scooter still enforces the limits stored in its controller."
    }
}
