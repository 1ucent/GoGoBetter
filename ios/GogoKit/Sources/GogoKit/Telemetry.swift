import Foundation

// MARK: - Updates

/// A partial state update decoded from one telemetry frame.
public struct TelemetryUpdate: Sendable, Equatable {
    public var batteryPercent: Int?
    public var rangeKilometers: Double?
    public var odometerKilometers: Double?
    public var tripKilometers: Double?
    public var rideTimeSeconds: Int?
    public var speedKph: Double?
    public var gear: Gear?
    public var isLocked: Bool?
    public var headlightOn: Bool?
    public var cruiseOn: Bool?
    public var moodLightOn: Bool?
    public var zeroStartEnabled: Bool?
    public var regen: RegenLevel?
    public var scooterUnit: UnitSystem?
    public var speedLimitsKph: [Int]?
    public var batteryTemperatureC: Int?
    public var autoPowerOffIndex: Int?

    public init() {}
}

public struct FirmwareInfo: Sendable, Equatable {
    public var meterModeCode: String
    public var meterVersion: String
    public var meterVersionCode: Int
    public var controllerSoft: String?
    public var controllerHardware: String?

    public init(
        meterModeCode: String,
        meterVersion: String,
        meterVersionCode: Int,
        controllerSoft: String? = nil,
        controllerHardware: String? = nil
    ) {
        self.meterModeCode = meterModeCode
        self.meterVersion = meterVersion
        self.meterVersionCode = meterVersionCode
        self.controllerSoft = controllerSoft
        self.controllerHardware = controllerHardware
    }
}

public struct HistoryTrip: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var ridingDate: UInt32
    public var ridingSeconds: Int
    public var maxSpeedKph: Int
    public var timePeriod: UInt8
    public var mileageKilometers: Int

    public init(
        id: UUID = UUID(),
        ridingDate: UInt32,
        ridingSeconds: Int,
        maxSpeedKph: Int,
        timePeriod: UInt8,
        mileageKilometers: Int
    ) {
        self.id = id
        self.ridingDate = ridingDate
        self.ridingSeconds = ridingSeconds
        self.maxSpeedKph = maxSpeedKph
        self.timePeriod = timePeriod
        self.mileageKilometers = mileageKilometers
    }
}

// MARK: - Events

public enum ScooterEvent: Sendable {
    case protocolVersion(Int)
    case auth(ok: Bool, sort: Int?, sessionKey: [UInt8]?)
    case telemetry(TelemetryUpdate)
    case firmware(FirmwareInfo)
    case fault(code: String)
    case charging(Bool)
    case controlAck(item: UInt8, raw: [UInt8])
    case selfCheck(mask: UInt8)
    case historyBatch(date: UInt32, trips: [HistoryTrip])
    case nearingUnlockAck(ok: Bool)
    case unknown(cmd: UInt8, payload: [UInt8])
}

// MARK: - Command bytes

public enum ScooterCommand: UInt8, Sendable {
    case auth = 0x02
    case authReply = 0x03
    case firmware = 0x04
    case firmwareReply = 0x05
    case timeSync = 0x06
    case timeReply = 0x07
    case fault = 0x08
    case faultAck = 0x09
    case charging = 0x0A
    case chargingAck = 0x0B
    case version = 0x0C
    case versionReply = 0x0D
    case control = 0x32
    case controlReply = 0x33
    case selfCheck = 0x34
    case selfCheckReply = 0x35
    case params = 0x37
    case paramsReply = 0x38
    case historyReady = 0x62
    case historyRequest = 0x63
    case historyData = 0x64
    case historyAck = 0x65
    case nearUnlock = 0x70
    case nearUnlockReply = 0x71
}

// MARK: - Decoder

public struct TelemetryDecoder: Sendable {
    public var protocolVersion: Int

    public init(protocolVersion: Int = 0) {
        self.protocolVersion = protocolVersion
    }

    public func event(cmd: UInt8, payload: [UInt8]) -> ScooterEvent {
        switch ScooterCommand(rawValue: cmd) {
        case .versionReply:
            let version = payload.count >= 2 ? (Int(payload[0]) << 8) | Int(payload[1]) : 0
            return .protocolVersion(version)

        case .authReply:
            let reply = AuthChallenge.interpretReply(payload)
            return .auth(ok: reply.ok, sort: reply.sort, sessionKey: reply.sessionKey)

        case .paramsReply:
            guard let group = payload.first else { return .unknown(cmd: cmd, payload: payload) }
            return .telemetry(decodeGroup(Int(group), payload: payload))

        case .firmwareReply:
            return .firmware(decodeFirmware(payload))

        case .fault:
            let code = payload.count > 1 ? String(format: "%02X", payload[1]) : ""
            return .fault(code: code)

        case .charging:
            return .charging((payload.first ?? 0) == 1)

        case .controlReply:
            guard let item = payload.first else { return .unknown(cmd: cmd, payload: payload) }
            return .controlAck(item: item, raw: Array(payload.dropFirst()))

        case .selfCheckReply:
            return .selfCheck(mask: payload.first ?? 0)

        case .historyData:
            return decodeHistory(payload)

        case .nearUnlockReply:
            return .nearingUnlockAck(ok: (payload.first ?? 1) == 0)

        default:
            return .unknown(cmd: cmd, payload: payload)
        }
    }

    private func decodeGroup(_ group: Int, payload: [UInt8]) -> TelemetryUpdate {
        var update = TelemetryUpdate()
        switch group {
        case 1 where payload.count >= 34:
            // The controller reports group-1 distances in tenths (deci-km), so
            // divide by 10 for kilometers.
            update.odometerKilometers = Double(be32(payload, 1)) / 10
            update.rideTimeSeconds = be32(payload, 5)
            update.tripKilometers = Double(be32(payload, 9)) / 10
            update.speedKph = Double(be16(payload, 32))
            update.batteryPercent = Int(payload[21])
            update.rangeKilometers = Double(be16(payload, 22)) / 10

        case 2 where payload.count >= 11:
            update.headlightOn = payload[1] == 1
            update.autoPowerOffIndex = Int(payload[2])
            update.scooterUnit = UnitSystem.fromControlValue(payload[3])
            update.gear = Gear(rawValue: Int(payload[4]))
            update.isLocked = payload[5] == 1
            update.zeroStartEnabled = payload[7] == 0
            update.cruiseOn = payload[8] == 1
            let rawRegen = protocolVersion > 0 ? Int(payload[9]) : Int(payload[9]) - 1
            update.regen = RegenLevel(rawValue: max(0, min(2, rawRegen)))
            update.moodLightOn = payload[10] == 1

        case 3 where payload.count >= 4:
            update.speedLimitsKph = [Int(payload[1]), Int(payload[2]), Int(payload[3])]

        case 4 where payload.count >= 27:
            update.batteryTemperatureC = Int(payload[26]) - 50

        default:
            break
        }
        return update
    }

    private func decodeFirmware(_ payload: [UInt8]) -> FirmwareInfo {
        func ascii(_ range: Range<Int>) -> String {
            guard payload.count > range.upperBound - 1 else { return "" }
            return String(bytes: payload[range], encoding: .ascii) ?? ""
        }
        let version = payload.count > 6 ? "V\(payload[4]).\(payload[5]).\(payload[6])" : "V0.0.0"
        return FirmwareInfo(
            meterModeCode: ascii(0..<3),
            meterVersion: version,
            meterVersionCode: payload.count > 8 ? be16(payload, 7) : 0,
            controllerSoft: payload.count > 11 ? "V\(payload[9]).\(payload[10]).\(payload[11])" : nil,
            controllerHardware: payload.count > 14 ? "V\(payload[12]).\(payload[13]).\(payload[14])" : nil
        )
    }

    private func decodeHistory(_ payload: [UInt8]) -> ScooterEvent {
        guard payload.count >= 4 else {
            return .unknown(cmd: ScooterCommand.historyData.rawValue, payload: payload)
        }
        let date = UInt32(be32(payload, 0))
        var trips: [HistoryTrip] = []
        var offset = 4
        while offset + 7 <= payload.count {
            let record = Array(payload[offset..<(offset + 7)])
            trips.append(
                HistoryTrip(
                    ridingDate: date,
                    ridingSeconds: (Int(record[0]) << 8) | Int(record[1]),
                    maxSpeedKph: (Int(record[2]) << 8) | Int(record[3]),
                    timePeriod: record[4],
                    mileageKilometers: (Int(record[5]) << 8) | Int(record[6])
                )
            )
            offset += 7
        }
        return .historyBatch(date: date, trips: trips)
    }
}

// MARK: - Byte helpers

@inline(__always) func be16(_ bytes: [UInt8], _ index: Int) -> Int {
    guard bytes.count > index + 1 else { return 0 }
    return (Int(bytes[index]) << 8) | Int(bytes[index + 1])
}

@inline(__always) func be32(_ bytes: [UInt8], _ index: Int) -> Int {
    guard bytes.count > index + 3 else { return 0 }
    return (Int(bytes[index]) << 24)
        | (Int(bytes[index + 1]) << 16)
        | (Int(bytes[index + 2]) << 8)
        | Int(bytes[index + 3])
}

