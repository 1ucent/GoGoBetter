import Foundation
import GogoKit

/// Transport used by the UI. Implemented by the demo link (used by previews and
/// by the localhost preview) and by the CoreBluetooth link.
@MainActor
protocol ScooterLink: AnyObject {
    var onEvent: ((ScooterEvent) -> Void)? { get set }
    var onState: ((ConnectionState) -> Void)? { get set }
    var protocolVersion: Int { get }

    func connect() async
    func disconnect()
    func send(_ command: ScooterCommand, payload: [UInt8]) async throws
    func send(_ command: ControlCommand) async throws
    func requestGroup(_ group: Int) async
}

extension ScooterLink {
    func send(_ command: ScooterCommand) async throws {
        try await send(command, payload: [])
    }
}

// MARK: - Demo

/// In-memory scooter used for previews, UI review and offline demos.
/// Replies with the same `ScooterEvent`s the real link emits, so the UI code
/// path is identical to a live connection.
@MainActor
final class DemoScooterLink: ScooterLink {
    var onEvent: ((ScooterEvent) -> Void)?
    var onState: ((ConnectionState) -> Void)?
    private(set) var protocolVersion: Int = 1

    private var locked = true
    private var gear: Gear = .medium
    private var headlight = false
    private var zeroStart = false
    private var regen: RegenLevel = .medium
    private var moodLight = false
    private var cruise = false
    private var unit: UnitSystem = .metric
    private var battery = 84
    private var rangeKm: Double = 386
    private var odometerKm: Double = 6630
    private var rideSeconds = 134_640

    func connect() async {
        onState?(.connecting)
        try? await Task.sleep(nanoseconds: 450_000_000)
        protocolVersion = 1
        onEvent?(.protocolVersion(1))
        onState?(.connected)
        emitGroup2()
        emitGroup1()
    }

    func disconnect() {
        onState?(.disconnected)
    }

    func requestGroup(_ group: Int) async {
        switch group {
        case 1: emitGroup1()
        case 2: emitGroup2()
        default: break
        }
    }

    func send(_ command: ScooterCommand, payload: [UInt8]) async throws {
        switch command {
        case .params:
            await requestGroup(Int(payload.first ?? 1))
        case .version:
            onEvent?(.protocolVersion(protocolVersion))
        case .firmware:
            onEvent?(.firmware(FirmwareInfo(
                meterModeCode: "GOG",
                meterVersion: "V1.2.3",
                meterVersionCode: 300,
                controllerSoft: "V1.0.12",
                controllerHardware: "V2.1.0"
            )))
        case .selfCheck:
            onEvent?(.selfCheck(mask: 0x00))
        case .historyRequest:
            onEvent?(.historyBatch(date: 0, trips: []))
        default:
            break
        }
    }

    func send(_ command: ControlCommand) async throws {
        switch command.item {
        case .lock:
            locked = command.value == 1
        case .gear:
            gear = Gear(rawValue: Int(command.value)) ?? gear
        case .headLamp:
            headlight = command.value == 1
        case .zeroStart:
            zeroStart = command.value == 0
        case .unit:
            unit = UnitSystem.fromControlValue(UInt8(command.value & 0xFF))
        case .energyRecovery:
            regen = RegenLevel(rawValue: Int(command.value)) ?? regen
        case .moodLight:
            moodLight = command.value == 1
        case .cruise:
            cruise = command.value == 1
        default:
            break
        }
        onEvent?(.controlAck(item: command.item.rawValue, raw: [UInt8(command.value & 0xFF)]))
        emitGroup2()
    }

    private func emitGroup1() {
        var update = TelemetryUpdate()
        update.batteryPercent = battery
        update.rangeKilometers = rangeKm
        update.odometerKilometers = odometerKm
        update.rideTimeSeconds = rideSeconds
        update.speedKph = 0
        onEvent?(.telemetry(update))
    }

    private func emitGroup2() {
        var update = TelemetryUpdate()
        update.isLocked = locked
        update.gear = gear
        update.headlightOn = headlight
        update.zeroStartEnabled = zeroStart
        update.regen = regen
        update.moodLightOn = moodLight
        update.scooterUnit = unit
        update.cruiseOn = cruise
        onEvent?(.telemetry(update))
    }
}
