import Foundation
import Observation
import UIKit
import GogoKit

/// Single source of truth for the dashboard and settings screen.
@MainActor
@Observable
final class ScooterStore {
    // MARK: Live state
    private(set) var connection: ConnectionState = .disconnected
    private(set) var snapshot = ScooterSnapshot(name: "GOGO One")
    private(set) var faults: [ScooterFault] = []
    private(set) var firmware: FirmwareInfo?
    private(set) var isBusy = false
    private(set) var isCharging = false
    var lastError: String?

    // MARK: Preferences
    /// Imperial is the app default (per product spec); the scooter keeps its own
    /// unit, read on connect and mirrored here.
    var unit: UnitSystem = .imperial
    var gearLimitEnabled = false
    var scooterImageData: Data?
    var profileImageData: Data?

    private var link: ScooterLink?
    private var injectedLink: ScooterLink?
    private var pairingLink: BluetoothScooterLink?
    private let defaults = UserDefaults.standard
    private let auth: AuthService
    private let account = AccountClient()
    private var sessionToken: String?

    // MARK: Account

    private(set) var accountEmail: String?
    private(set) var isSigningIn = false
    var isSignedIn: Bool { sessionToken != nil }

    /// Demo mode: dashboard + controls on simulated data, no account.
    private(set) var isDemoMode = false
    /// The gate is shown until the user signs in or picks the demo scooter.
    var needsLogin: Bool { !isSignedIn && !isDemoMode }

    // MARK: Pairing / transport

    /// True when the dashboard is driving a real CoreBluetooth link.
    private(set) var usesBluetooth = false
    private(set) var discovered: [BluetoothScooterLink.Discovered] = []
    private(set) var isScanningForPairing = false

    var transportLabel: String { usesBluetooth ? "Bluetooth" : "Demo" }

    init(link: ScooterLink? = nil, auth: AuthService = RemoteAuthService()) {
        self.injectedLink = link
        self.auth = auth
        self.sessionToken = Keychain.readToken()
        self.accountEmail = defaults.string(forKey: "gogo.accountEmail")
        self.isDemoMode = defaults.bool(forKey: "gogo.demo")
        if let saved = defaults.string(forKey: "gogo.unit"), let value = UnitSystem(rawValue: saved) {
            unit = value
        }
        if let name = defaults.string(forKey: "gogo.scooterName"), !name.isEmpty {
            snapshot.name = name
        }
        if defaults.object(forKey: "gogo.zeroStart") != nil {
            snapshot.zeroStartEnabled = defaults.bool(forKey: "gogo.zeroStart")
        }
        if let raw = defaults.object(forKey: "gogo.regen") as? Int, let level = RegenLevel(rawValue: raw) {
            snapshot.regen = level
        }
        scooterImageData = try? Data(contentsOf: Self.imageURL)
        profileImageData = try? Data(contentsOf: Self.profileImageURL)
    }

    /// Where the custom scooter photo is kept (survives relaunches).
    static var imageURL: URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("scooter.jpg")
    }

    /// Where the profile picture is kept (survives relaunches).
    static var profileImageURL: URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("profile.jpg")
    }

    /// Custom photo for the dashboard hero, when the user picked one.
    var heroImage: UIImage? {
        scooterImageData.flatMap { UIImage(data: $0) }
    }

    /// Profile picture for the tab bar and Profile screen.
    var profileImage: UIImage? {
        profileImageData.flatMap { UIImage(data: $0) }
    }

    // MARK: Derived values

    var isConnected: Bool { connection.isConnected }
    var batteryPercent: Int { snapshot.batteryPercent }
    var isLocked: Bool { snapshot.isLocked }
    var rangeText: String { unit.formattedDistance(kilometers: snapshot.rangeKilometers) }
    var odometerText: String { unit.formattedDistance(kilometers: snapshot.odometerKilometers) }
    var rideTimeText: String { unit.formattedRideTime(seconds: snapshot.rideTimeSeconds) }

    // MARK: Lifecycle

    func start() async {
        await restoreSession()
        guard !needsLogin else { return }

        if let injectedLink {
            attach(injectedLink)
            await injectedLink.connect()
            try? await injectedLink.send(.firmware)
            await injectedLink.requestGroup(2)
            await injectedLink.requestGroup(1)
            return
        }
        if isDemoMode {
            await connectDemo()
            return
        }
        if defaults.string(forKey: "gogo.linkMode") == "bluetooth",
           let saved = defaults.string(forKey: "gogo.pairedPeripheral"),
           let identifier = UUID(uuidString: saved) {
            await connectBluetooth(identifier: identifier)
        } else {
            await connectDemo()
        }
    }

    /// Demo transport (no hardware) - used by previews and by the simulator.
    func connectDemo() async {
        link?.disconnect()
        usesBluetooth = false
        defaults.set("demo", forKey: "gogo.linkMode")
        let demo = DemoScooterLink()
        attach(demo)
        await demo.connect()
        try? await demo.send(.firmware)
        await demo.requestGroup(2)
        await demo.requestGroup(1)
    }

    /// Real CoreBluetooth transport.
    func connectBluetooth(identifier: UUID?) async {
        link?.disconnect()
        usesBluetooth = true
        defaults.set("bluetooth", forKey: "gogo.linkMode")
        if let identifier {
            defaults.set(identifier.uuidString, forKey: "gogo.pairedPeripheral")
        }
        let mac = defaults.string(forKey: "gogo.pairedMAC")
        let bluetooth = BluetoothScooterLink(identifier: identifier, mac: mac)
        attach(bluetooth)
        await bluetooth.connect()
    }

    /// MAC from the GOGO account (`CarDevice.bluetooth`); required for v1 scooters.
    func setPairedMAC(_ mac: String?) {
        if let mac, !mac.isEmpty {
            defaults.set(mac, forKey: "gogo.pairedMAC")
        } else {
            defaults.removeObject(forKey: "gogo.pairedMAC")
        }
    }

    // MARK: Account

    /// Demo mode: everything works on simulated data, no account required.
    func useDemoScooter() async {
        isDemoMode = true
        defaults.set(true, forKey: "gogo.demo")
        await connectDemo()
        show("Demo scooter ready")
    }

    /// Leaves demo mode and returns to the sign-in gate.
    func exitDemo() {
        isDemoMode = false
        defaults.set(false, forKey: "gogo.demo")
        stop()
    }

    /// Signs in, keeps the bearer token in the Keychain, then pulls the profile
    /// and the bound scooters (the list carries the MAC needed for v1 frames).
    func signIn(email: String, password: String) async throws {
        isSigningIn = true
        defer { isSigningIn = false }

        let session = try await auth.signIn(email: email, password: password)
        sessionToken = session.token
        Keychain.saveToken(session.token)
        accountEmail = session.email
        defaults.set(session.email, forKey: "gogo.accountEmail")
        isDemoMode = false
        defaults.set(false, forKey: "gogo.demo")
        show("Signed in as \(session.email)")

        await loadAccountData(token: session.token)
        if let saved = defaults.string(forKey: "gogo.pairedPeripheral"),
           let identifier = UUID(uuidString: saved) {
            await connectBluetooth(identifier: identifier)
        } else {
            await connectDemo()
        }
    }

    func signOut() {
        sessionToken = nil
        Keychain.deleteToken()
        accountEmail = nil
        isDemoMode = false
        defaults.set(false, forKey: "gogo.demo")
        defaults.removeObject(forKey: "gogo.accountEmail")
        stop()
        show("Signed out")
    }

    /// Validates a stored token on launch; code 3001 means it expired.
    func restoreSession() async {
        guard let token = sessionToken else { return }
        do {
            let user = try await account.user(token: token)
            if let email = user.email, !email.isEmpty {
                accountEmail = email
                defaults.set(email, forKey: "gogo.accountEmail")
            }
            applyAccountScooters(try await account.scooters(token: token))
        } catch let error as AccountError where error.isUnauthorised {
            signOut()
        } catch {
            // Offline launch: keep the token and try again later.
        }
    }

    private func loadAccountData(token: String) async {
        do {
            _ = try await account.user(token: token)
            applyAccountScooters(try await account.scooters(token: token))
        } catch let error as AccountError where error.isUnauthorised {
            signOut()
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func applyAccountScooters(_ scooters: [AccountScooter]) {
        guard let scooter = scooters.first else { return }
        if let mac = scooter.bluetooth, !mac.isEmpty {
            setPairedMAC(mac)
        }
        if let name = scooter.carName, !name.isEmpty, !defaults.bool(forKey: "gogo.nameCustom") {
            snapshot.name = name
            defaults.set(name, forKey: "gogo.scooterName")
        }
    }

    func startPairingScan() {
        if pairingLink == nil {
            pairingLink = BluetoothScooterLink(identifier: nil, mac: nil)
        }
        guard let pairingLink else { return }
        discovered = []
        isScanningForPairing = true
        pairingLink.onDiscovered = { [weak self] found in
            guard let self else { return }
            if let index = self.discovered.firstIndex(where: { $0.id == found.id }) {
                self.discovered[index] = found
            } else {
                self.discovered.append(found)
            }
        }
        pairingLink.startPairingScan()
    }

    func stopPairingScan() {
        isScanningForPairing = false
        pairingLink?.stopPairingScan()
    }

    func pair(with scooter: BluetoothScooterLink.Discovered) async {
        stopPairingScan()
        await connectBluetooth(identifier: scooter.id)
    }

    func unpair() {
        stopPairingScan()
        defaults.removeObject(forKey: "gogo.pairedPeripheral")
        defaults.removeObject(forKey: "gogo.pairedMAC")
        link?.disconnect()
        Task { await connectDemo() }
    }

    private func attach(_ newLink: ScooterLink) {
        link = newLink
        newLink.onState = { [weak self] state in
            self?.connection = state
        }
        newLink.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    func stop() {
        link?.disconnect()
        connection = .disconnected
    }

    // MARK: Events

    private func handle(_ event: ScooterEvent) {
        switch event {
        case .telemetry(let update):
            apply(update)
        case .fault(let code):
            guard !code.isEmpty, code != "00", code != "FF" else { return }
            faults.insert(ScooterFault(code: code), at: 0)
        case .firmware(let info):
            firmware = info
        case .charging(let charging):
            isCharging = charging
        case .protocolVersion(let version):
            snapshot.protocolVersion = version
        case .selfCheck, .controlAck, .historyBatch, .nearingUnlockAck, .auth, .unknown:
            break
        }
    }

    private func apply(_ update: TelemetryUpdate) {
        if let value = update.batteryPercent { snapshot.batteryPercent = value }
        if let value = update.rangeKilometers { snapshot.rangeKilometers = value }
        if let value = update.odometerKilometers { snapshot.odometerKilometers = value }
        if let value = update.rideTimeSeconds { snapshot.rideTimeSeconds = value }
        if let value = update.speedKph { snapshot.speedKph = value }
        if let value = update.gear { snapshot.gear = value }
        if let value = update.isLocked { snapshot.isLocked = value }
        if let value = update.headlightOn { snapshot.headlightOn = value }
        if let value = update.cruiseOn { snapshot.cruiseOn = value }
        if let value = update.moodLightOn { snapshot.moodLightOn = value }
        if let value = update.zeroStartEnabled { snapshot.zeroStartEnabled = value }
        if let value = update.regen { snapshot.regen = value }
        if let value = update.scooterUnit { snapshot.scooterUnit = value }
    }

    // MARK: Actions

    func toggleLock() async {
        let next = !snapshot.isLocked
        snapshot.isLocked = next
        await perform({ try await $0.send(.lock(next)) }, success: next ? "Locked" : "Unlocked") { [weak self] in
            self?.snapshot.isLocked = !next
        }
    }

    func cycleGear() async {
        let next = snapshot.gear.cycle
        let previous = snapshot.gear
        snapshot.gear = next
        await perform({ try await $0.send(.gear(next)) }, success: "Gear \(next.label)") { [weak self] in
            self?.snapshot.gear = previous
        }
    }

    func toggleHeadlight() async {
        let next = !snapshot.headlightOn
        snapshot.headlightOn = next
        await perform(
            { try await $0.send(.headlight(next)) },
            success: next ? "Headlight on" : "Headlight off"
        ) { [weak self] in
            self?.snapshot.headlightOn = !next
        }
    }

    func setZeroStart(_ enabled: Bool) async {
        snapshot.zeroStartEnabled = enabled
        let ok = await perform(
            { try await $0.send(.zeroStart(enabled)) },
            success: enabled ? "Zero start enabled" : "Zero start disabled"
        ) { [weak self] in
            self?.snapshot.zeroStartEnabled = !enabled
        }
        if ok { defaults.set(enabled, forKey: "gogo.zeroStart") }
    }

    func setUnit(_ newValue: UnitSystem) async {
        let previous = unit
        unit = newValue
        let ok = await perform(
            { try await $0.send(.unit(newValue)) },
            success: newValue == .imperial ? "Units: imperial (mi)" : "Units: metric (km)"
        ) { [weak self] in
            self?.unit = previous
        }
        if ok { defaults.set(newValue.rawValue, forKey: "gogo.unit") }
    }

    func setRegen(_ level: RegenLevel) async {
        let previous = snapshot.regen
        snapshot.regen = level
        let version = snapshot.protocolVersion
        let ok = await perform(
            { try await $0.send(.regen(level, protocolVersion: version)) },
            success: "Regenerative: \(level.title)"
        ) { [weak self] in
            self?.snapshot.regen = previous
        }
        if ok { defaults.set(level.rawValue, forKey: "gogo.regen") }
    }

    func rename(_ newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != snapshot.name else { return }
        snapshot.name = trimmed
        defaults.set(trimmed, forKey: "gogo.scooterName")
        defaults.set(true, forKey: "gogo.nameCustom")
        show("Name saved on this iPhone")
    }

    func setScooterImage(_ data: Data) {
        let normalized = Self.normalizedJPEG(data, maxSide: 1600) ?? data
        scooterImageData = normalized
        try? normalized.write(to: Self.imageURL, options: .atomic)
        show("Scooter image saved")
    }

    /// Persists a downscaled copy of the profile picture (max 512 px, JPEG).
    func setProfileImage(_ data: Data) {
        let normalized = Self.normalizedJPEG(data, maxSide: 512) ?? data
        profileImageData = normalized
        try? normalized.write(to: Self.profileImageURL, options: .atomic)
        show("Profile photo saved")
    }

    /// Re-encodes to JPEG and shrinks so a camera photo never lands on disk at full size.
    private static func normalizedJPEG(_ data: Data, maxSide: CGFloat, quality: CGFloat = 0.85) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return data }

        let scale = min(1, maxSide / longest)
        if scale >= 1 {
            return image.jpegData(compressionQuality: quality) ?? data
        }

        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let scaled = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return scaled.jpegData(compressionQuality: quality)
    }

    /// Re-reads the values the controller has stored (group 2 + gear limits).
    func syncFromScooter() async {
        guard isConnected else {
            lastError = ScooterError.notConnected.localizedDescription
            return
        }
        await link?.requestGroup(2)
        await link?.requestGroup(3)
        show("Values read from scooter")
    }

    // MARK: Toast

    private(set) var toast: String?
    private var toastTask: Task<Void, Never>?

    func show(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: Write helper

    @discardableResult
    private func perform(
        _ action: (ScooterLink) async throws -> Void,
        success: String,
        rollback: @escaping () -> Void
    ) async -> Bool {
        guard let link, isConnected else {
            lastError = ScooterError.notConnected.localizedDescription
            rollback()
            return false
        }
        isBusy = true
        defer { isBusy = false }
        do {
            try await action(link)
            show(success)
            return true
        } catch {
            lastError = error.localizedDescription
            rollback()
            return false
        }
    }
}

