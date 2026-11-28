import Foundation
import CoreBluetooth
import GogoKit

/// Real CoreBluetooth transport for the scooter.
///
/// iOS never exposes a peripheral's Bluetooth address, so the MAC used by the
/// v1 frame header comes from the GOGO account (`CarDevice.bluetooth`). When the
/// scooter answers the version check with 0 (v0 framing) no MAC is needed.
@MainActor
final class BluetoothScooterLink: NSObject, ScooterLink {
    struct Discovered: Identifiable, Hashable {
        let id: UUID
        let name: String
        let rssi: Int
        var mac: String? = nil
    }

    // GATT profile (see docs/01-BLE-PROTOCOL.md)
    private static let serviceUUID = CBUUID(string: "0000FFF0-0000-1000-8000-00805F9B34FB")
    private static let notifyUUID = CBUUID(string: "0000FFF1-0000-1000-8000-00805F9B34FB")
    private static let writeUUID = CBUUID(string: "0000FFF2-0000-1000-8000-00805F9B34FB")

    var onEvent: ((ScooterEvent) -> Void)?
    var onState: ((ConnectionState) -> Void)?
    var onDiscovered: ((Discovered) -> Void)?
    var onResolved: ((UUID, String?) -> Void)?
    var onRSSI: ((Int) -> Void)?

    var protocolVersion: Int { session?.protocolVersion ?? 0 }

    private let targetIdentifier: UUID?
    private let mac: String?
    private let targetName: String?
    /// MAC recovered from the advertisement's manufacturer data (company 0xFFFF).
    private var advertisedMAC: String?
    private let explicitServiceUUID: CBUUID?
    private let explicitNotifyUUID: CBUUID?
    private let explicitWriteUUID: CBUUID?
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var notifyCharacteristic: CBCharacteristic?
    private var writeCharacteristic: CBCharacteristic?
    private var servicesToProbe = 0
    private var servicesProbed = 0
    private var discoveredServiceUUIDs: [String] = []
    private var anyNotifyCharacteristic: CBCharacteristic?
    private var anyWriteCharacteristic: CBCharacteristic?
    private var preferredNotifies: [CBCharacteristic] = []
    private var pendingNotifyCount = 0
    private var notifySuccessCount = 0
    private var primaryNotifyOK = false
    private var session: ScooterSession?
    private var rssiTask: Task<Void, Never>?

    private var powerContinuation: CheckedContinuation<Void, Error>?
    private var scanContinuation: CheckedContinuation<CBPeripheral, Error>?
    private var connectContinuation: CheckedContinuation<Void, Error>?
    private var serviceContinuation: CheckedContinuation<Void, Error>?
    private var notifyContinuation: CheckedContinuation<Void, Error>?
    private var pairingScan = false

    init(
        identifier: UUID?,
        mac: String?,
        targetName: String? = nil,
        serviceUUID: String? = nil,
        notifyUUID: String? = nil,
        writeUUID: String? = nil
    ) {
        self.targetIdentifier = identifier
        self.mac = mac
        self.targetName = targetName
        self.explicitServiceUUID = Self.uuid(from: serviceUUID)
        self.explicitNotifyUUID = Self.uuid(from: notifyUUID)
        self.explicitWriteUUID = Self.uuid(from: writeUUID)
        super.init()
    }

    private static func uuid(from string: String?) -> CBUUID? {
        guard let string else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : CBUUID(string: trimmed)
    }

    // MARK: ScooterLink

    func connect() async {
        onState?(.connecting)
        do {
            try await ensurePoweredOn()
            let peripheral = try await resolvePeripheral()
            self.peripheral = peripheral
            onResolved?(peripheral.identifier, advertisedMAC)
            peripheral.delegate = self

            try await connect(peripheral)
            try await discoverGATT(on: peripheral)

            // Prefer the MAC the scooter advertises; fall back to the stored one.
            let session = ScooterSession(mac: advertisedMAC ?? mac) { [weak self] frame in
                guard let self, let peripheral = self.peripheral else {
                    throw ScooterError.notConnected
                }
                try await self.write(frame, to: peripheral)
            }
            session.onEvent = { [weak self] event in
                self?.onEvent?(event)
            }
            self.session = session

            try await session.handshake()
            session.startPolling()
            startRSSIPolling()
            onState?(.connected)
        } catch {
            onState?(.failed(error.localizedDescription))
            disconnect()
        }
    }

    func disconnect() {
        session?.stop()
        session = nil
        central?.stopScan()
        stopRSSIPolling()

        // Fail anything waiting so a replaced link can deallocate cleanly.
        if let pending = powerContinuation {
            powerContinuation = nil
            pending.resume(throwing: ScooterError.notConnected)
        }
        if let pending = scanContinuation {
            scanContinuation = nil
            pending.resume(throwing: ScooterError.peripheralNotFound)
        }
        if let pending = connectContinuation {
            connectContinuation = nil
            pending.resume(throwing: ScooterError.notConnected)
        }
        if let pending = serviceContinuation {
            serviceContinuation = nil
            pending.resume(throwing: ScooterError.notConnected)
        }
        if let pending = notifyContinuation {
            notifyContinuation = nil
            pending.resume(throwing: ScooterError.notConnected)
        }

        if let peripheral, let central {
            central.cancelPeripheralConnection(peripheral)
        }
        peripheral = nil
        notifyCharacteristic = nil
        writeCharacteristic = nil
        onState?(.disconnected)
    }

    func send(_ command: ScooterCommand, payload: [UInt8]) async throws {
        guard let session else { throw ScooterError.notConnected }
        try await session.send(command, payload: payload)
    }

    func send(_ command: ControlCommand) async throws {
        guard let session else { throw ScooterError.notConnected }
        try await session.sendControl(command)
    }

    func requestGroup(_ group: Int) async {
        await session?.requestGroup(group)
    }

    // MARK: Pairing scan

    func startPairingScan() {
        pairingScan = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        }
        central?.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    func stopPairingScan() {
        pairingScan = false
        central?.stopScan()
    }

    // MARK: RSSI (proximity for auto-lock)

    private func startRSSIPolling() {
        stopRSSIPolling()
        rssiTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let peripheral = self.peripheral else { return }
                peripheral.readRSSI()
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
    }

    private func stopRSSIPolling() {
        rssiTask?.cancel()
        rssiTask = nil
    }

    // MARK: Power / discovery

    private func ensurePoweredOn() async throws {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        }
        guard let central else {
            throw ScooterError.bluetoothUnavailable("no central manager")
        }
        if central.state == .poweredOn { return }

        try await withCheckedThrowingContinuation { continuation in
            powerContinuation = continuation
        }
    }

    private func resolvePeripheral() async throws -> CBPeripheral {
        guard let central else {
            throw ScooterError.bluetoothUnavailable("no central manager")
        }
        // Always scan so we can read the MAC from the advertisement — the stored
        // MAC may be stale, and the advertised one is authoritative. `didDiscover`
        // matches by identifier or name.

        onState?(.scanning)
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )

        return try await withCheckedThrowingContinuation { continuation in
            scanContinuation = continuation
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard let self, let pending = self.scanContinuation else { return }
                self.scanContinuation = nil
                self.central?.stopScan()
                pending.resume(throwing: ScooterError.peripheralNotFound)
            }
        }
    }

    private func connect(_ peripheral: CBPeripheral) async throws {
        guard let central else { throw ScooterError.notConnected }
        try await withCheckedThrowingContinuation { continuation in
            connectContinuation = continuation
            central.connect(peripheral, options: nil)
        }
    }

    private func discoverGATT(on peripheral: CBPeripheral) async throws {
        servicesToProbe = 0
        servicesProbed = 0
        discoveredServiceUUIDs = []
        anyNotifyCharacteristic = nil
        anyWriteCharacteristic = nil
        preferredNotifies = []
        pendingNotifyCount = 0
        notifySuccessCount = 0
        primaryNotifyOK = false
        notifyCharacteristic = nil
        writeCharacteristic = nil

        try await withCheckedThrowingContinuation { continuation in
            serviceContinuation = continuation
            if let explicitServiceUUID {
                peripheral.discoverServices([explicitServiceUUID])
            } else {
                // Discover every service: the scooter is not guaranteed to use FFF0.
                peripheral.discoverServices(nil)
            }
        }
    }

    /// Splits a frame to the write MTU, using write-without-response when the
    /// characteristic supports it (the scooter's normal mode).
    private func write(_ frame: [UInt8], to peripheral: CBPeripheral) async throws {
        guard let characteristic = writeCharacteristic else {
            throw ScooterError.notConnected
        }
        let type: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        let mtu = max(20, peripheral.maximumWriteValueLength(for: type))
        var offset = 0
        while offset < frame.count {
            let end = min(offset + mtu, frame.count)
            peripheral.writeValue(Data(frame[offset..<end]), for: characteristic, type: type)
            offset = end
            if offset < frame.count {
                try? await Task.sleep(nanoseconds: 15_000_000)
            }
        }
    }
}

// The central manager is created with `queue: .main`, so every delegate callback
// already runs on the main actor. `@preconcurrency` defers the isolation check to
// runtime, which keeps the Swift 6 language mode happy without extra hops.
extension BluetoothScooterLink: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if let continuation = powerContinuation {
                powerContinuation = nil
                continuation.resume()
            }
        case .unauthorized, .unsupported, .poweredOff:
            let reason = central.state == .poweredOff ? "Bluetooth is off" : "Bluetooth is not permitted"
            if let continuation = powerContinuation {
                powerContinuation = nil
                continuation.resume(throwing: ScooterError.bluetoothUnavailable(reason))
            }
            onState?(.failed(reason))
        default:
            break
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name
            ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? "Unknown scooter"

        if let mac = Self.macFromAdvertisement(advertisementData) {
            advertisedMAC = mac
        }

        if pairingScan {
            onDiscovered?(Discovered(
                id: peripheral.identifier,
                name: name,
                rssi: RSSI.intValue,
                mac: Self.macFromAdvertisement(advertisementData)
            ))
            return
        }

        guard let pending = scanContinuation else { return }
        let matchesIdentifier = targetIdentifier.map { $0 == peripheral.identifier } ?? false
        guard matchesIdentifier || matchesTargetName(name) else { return }
        scanContinuation = nil
        central.stopScan()
        pending.resume(returning: peripheral)
    }

    /// The scooter advertises its MAC in manufacturer-specific data as company
    /// 0xFFFF followed by the six address bytes. iOS cannot read the MAC
    /// directly, so this is how the v1 framer gets it.
    private static func macFromAdvertisement(_ advertisementData: [String: Any]) -> String? {
        guard let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else {
            return nil
        }
        let bytes = [UInt8](data)
        let macBytes: [UInt8]
        if bytes.count >= 8, bytes[0] == 0xFF, bytes[1] == 0xFF {
            macBytes = Array(bytes[2..<8])
        } else if bytes.count == 6 {
            macBytes = bytes
        } else {
            return nil
        }
        return macBytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    /// When the user gave the scooter's advertised name, only connect to a
    /// peripheral whose name matches (case-insensitive; exact or contained).
    private func matchesTargetName(_ name: String) -> Bool {
        let reported = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reported.isEmpty, reported.lowercased() != "unknown scooter" else { return false }

        if let targetName, !targetName.isEmpty {
            let target = targetName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if reported.lowercased() == target || reported.lowercased().contains(target) {
                return true
            }
        }
        // The vendor app only pairs scooters whose advertised name contains
        // `LQ-`, `Hi-` or `megawheels-`.
        return ScooterName.isGogoScooter(reported)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        if let continuation = connectContinuation {
            connectContinuation = nil
            continuation.resume()
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        if let continuation = connectContinuation {
            connectContinuation = nil
            continuation.resume(throwing: error ?? ScooterError.peripheralNotFound)
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        session?.stop()
        session = nil
        onState?(.disconnected)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let continuation = serviceContinuation else { return }
        if let error {
            serviceContinuation = nil
            continuation.resume(throwing: error)
            return
        }

        let services = peripheral.services ?? []
        guard !services.isEmpty else {
            serviceContinuation = nil
            continuation.resume(throwing: ScooterError.protocolViolation("the scooter exposed no GATT services"))
            return
        }

        discoveredServiceUUIDs = services.map(\.uuid.uuidString)
        servicesToProbe = services.count
        servicesProbed = 0

        // Probe every service so we work with models that do not use FFF0/FFF1/FFF2.
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard serviceContinuation != nil else { return }
        servicesProbed += 1

        if error == nil, let characteristics = service.characteristics {
            let preferred = explicitServiceUUID.map { $0 == service.uuid } ?? (service.uuid == Self.serviceUUID)

            // In the vendor service use the documented FFF1 notify / FFF2 write.
            let docNotify = (preferred && explicitNotifyUUID == nil)
                ? characteristics.first { $0.uuid == Self.notifyUUID } : nil
            let docWrite = (preferred && explicitWriteUUID == nil)
                ? characteristics.first { $0.uuid == Self.writeUUID } : nil
            let notify = docNotify ?? characteristics.first(where: { matchesNotify($0) })
            let writable = docWrite ?? characteristics.first(where: { matchesWrite($0) })

            if preferred {
                preferredNotifies = characteristics.filter { Self.isNotifiable($0) }
            }

            if anyNotifyCharacteristic == nil { anyNotifyCharacteristic = notify }
            if anyWriteCharacteristic == nil { anyWriteCharacteristic = writable }

            // Prefer a notify + write pair on the same service (FFF0 wins ties).
            if let notify, let writable, notifyCharacteristic == nil || preferred {
                notifyCharacteristic = notify
                writeCharacteristic = writable
            }
        }

        guard servicesProbed >= servicesToProbe else { return }
        finalizeGATT(on: peripheral)
    }

    private func finalizeGATT(on peripheral: CBPeripheral) {
        guard let continuation = serviceContinuation else { return }
        serviceContinuation = nil

        // Fall back to a notify/write pair spread across different services.
        if notifyCharacteristic == nil { notifyCharacteristic = anyNotifyCharacteristic }
        if writeCharacteristic == nil { writeCharacteristic = anyWriteCharacteristic }

        guard let primaryNotify = notifyCharacteristic, writeCharacteristic != nil else {
            let uuids = discoveredServiceUUIDs.isEmpty ? "none" : discoveredServiceUUIDs.joined(separator: ", ")
            continuation.resume(throwing: ScooterError.protocolViolation(
                "no notify/write characteristic found (services: \(uuids))"
            ))
            return
        }

        // Subscribe to every notifiable characteristic of the vendor service so
        // replies are received whichever channel the scooter answers on (FFF1/FFF3).
        var notifies = preferredNotifies
        if !notifies.contains(where: { $0.uuid == primaryNotify.uuid }) {
            notifies.insert(primaryNotify, at: 0)
        }
        if notifies.isEmpty { notifies = [primaryNotify] }

        pendingNotifyCount = notifies.count
        notifySuccessCount = 0
        primaryNotifyOK = false
        notifyContinuation = continuation
        for characteristic in notifies {
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    private static func isNotifiable(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate)
    }

    private static func isWritable(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.properties.contains(.writeWithoutResponse) || characteristic.properties.contains(.write)
    }

    /// Honours an explicit notify UUID when the user supplied the model's
    /// `BleUUID` mapping; otherwise falls back to the characteristic properties.
    private func matchesNotify(_ characteristic: CBCharacteristic) -> Bool {
        if let explicitNotifyUUID { return characteristic.uuid == explicitNotifyUUID }
        return Self.isNotifiable(characteristic)
    }

    private func matchesWrite(_ characteristic: CBCharacteristic) -> Bool {
        if let explicitWriteUUID { return characteristic.uuid == explicitWriteUUID }
        return Self.isWritable(characteristic)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard notifyContinuation != nil else { return }
        pendingNotifyCount -= 1
        if error == nil {
            notifySuccessCount += 1
            if characteristic.uuid == notifyCharacteristic?.uuid {
                primaryNotifyOK = true
            }
        }
        guard pendingNotifyCount <= 0 else { return }
        let continuation = notifyContinuation
        notifyContinuation = nil
        // The primary channel (FFF1) must be live; secondary channels are best effort.
        if notifySuccessCount > 0 && primaryNotifyOK {
            continuation?.resume()
        } else {
            continuation?.resume(throwing: error ?? ScooterError.notConnected)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didReadRSSI RSSI: NSNumber,
        error: Error?
    ) {
        guard error == nil else { return }
        onRSSI?(RSSI.intValue)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard error == nil, let data = characteristic.value else { return }
        let bytes = [UInt8](data)
        Task { @MainActor [weak self] in
            self?.session?.receive(bytes)
        }
    }
}


