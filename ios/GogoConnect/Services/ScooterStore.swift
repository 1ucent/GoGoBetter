import Foundation
import SwiftUI
import Observation
import UIKit
import CoreLocation
import ActivityKit
import GogoKit

/// Light / dark / follow-system choice for the whole app.
enum AppearanceMode: String, CaseIterable {
    case auto
    case light
    case dark

    var title: String {
        switch self {
        case .auto: return "Auto"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// How the wallpaper is styled: blur it or dim it.
enum BackgroundTreatment: String, CaseIterable {
    case blur
    case dim

    var title: String {
        switch self {
        case .blur: return "Blur"
        case .dim: return "Dim"
        }
    }
}

/// A saved place where the scooter should never auto-lock (home, work…).
struct LockExceptionZone: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radiusMeters: Double = 60
}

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
    private(set) var lastConnectionError: String?

    // MARK: Preferences
    /// Imperial is the app default (per product spec); the scooter keeps its own
    /// unit, read on connect and mirrored here.
    var unit: UnitSystem = .imperial
    var gearLimitEnabled = false
    var scooterImageData: Data?
    var profileImageData: Data?

    // MARK: Dashboard layout customization

    /// Normalized (0…1) position of the lock control inside the hero.
    var lockX: Double = 0.62
    var lockY: Double = 0.50
    var lockScale: Double = 1.0

    /// Scooter image transform: scale multiplier + offset in points.
    var scooterScale: Double = 1.0
    var scooterOffsetX: Double = 0
    var scooterOffsetY: Double = 0

    // MARK: Battery display

    /// Show the numeric percentage next to the battery icon.
    var showBatteryPercent: Bool = true

    // MARK: Real-world range (A10)

    /// Replace the scooter's own range with the A10 real-world model.
    var realWorldRangeEnabled: Bool = false

    // MARK: Appearance

    /// Accent color choice; persisted name from `AccentPalette.options`.
    var accentName: String = "blue"

    /// Custom accent picked with the system color picker; overrides `accentName`.
    var customAccent: Color?

    /// Light / dark / system appearance.
    var appearanceMode: AppearanceMode = .auto

    /// Show the range chip in the Home top bar.
    var showRangeChip: Bool = true

    // MARK: Security

    /// Lock the scooter when the phone walks away from it (RSSI-based).
    var autoLockEnabled: Bool = true

    /// Unlock automatically whenever the scooter reconnects.
    var autoUnlockOnConnect: Bool = true

    // MARK: Hero style

    /// Lock outline shape (`LockShape` raw value).
    var lockShape: String = "circle"

    /// Style flags for the custom scooter image.
    var scooterImageBorder: Bool = false
    var scooterImageRounded: Bool = false

    // MARK: Background

    /// Custom app background image (cropped to the screen's aspect ratio).
    var backgroundImageData: Data?

    /// Whether the wallpaper is blurred or dimmed, and how much.
    var backgroundTreatment: BackgroundTreatment = .dim
    var backgroundBlurAmount: Double = 12
    var backgroundDimAmount: Double = 0.7

    // MARK: Tips

    /// Show the rotating scooter tips card on Home.
    var showTips: Bool = true
    private(set) var tipIndex: Int = 0

    // MARK: Auto-lock exceptions

    /// Places where auto lock must not engage (home, work…).
    var lockExceptionZones: [LockExceptionZone] = []

    private var link: ScooterLink?
    private var injectedLink: ScooterLink?
    private var pairingLink: BluetoothScooterLink?
    private var autoPairTask: Task<Void, Never>?
    private var liveActivity: Activity<ScooterActivityAttributes>?
    private var lowRSSICount = 0
    private var unlockArmed = false
    private var lastRSSI: Int?
    private let defaults = UserDefaults.standard
    private let auth: AuthService
    private let account = AccountClient()
    private var sessionToken: String?

    // MARK: Account

    private(set) var accountEmail: String?
    private(set) var isSigningIn = false
    var isSignedIn: Bool { sessionToken != nil }

    /// Demo mode runs the in-memory scooter, no account needed.
    private(set) var isDemoMode = false

    /// Blocking safety + account-risk notice must be accepted first.
    private(set) var hasAcceptedSafetyNotice: Bool = false

    /// The gate is shown until the user signs in (or picks a demo scooter).
    var needsLogin: Bool { !isSignedIn && !isDemoMode }

    /// First launch shows the safety notice before anything else.
    var needsSafetyNotice: Bool { !hasAcceptedSafetyNotice }

    // MARK: Pairing / transport

    /// True when the dashboard is driving a real CoreBluetooth link.
    private(set) var usesBluetooth = false
    private(set) var discovered: [BluetoothScooterLink.Discovered] = []
    private(set) var isScanningForPairing = false

    var transportLabel: String {
        if usesBluetooth {
            return connection.isConnected ? "Bluetooth" : "Bluetooth (disconnected)"
        }
        return "Not paired"
    }

    /// Human-readable connection state (Home hint + Settings header).
    var connectionStatusText: String {
        switch connection {
        case .disconnected:
            if let lastConnectionError { return "Not connected — \(lastConnectionError)" }
            return "Not connected"
        case .scanning: return "Scanning for scooter…"
        case .connecting: return "Connecting…"
        case .connected: return "Connected to \(snapshot.name)"
        case .failed(let reason): return "Not connected — \(reason)"
        }
    }

    init(link: ScooterLink? = nil, auth: AuthService = RemoteAuthService()) {
        self.injectedLink = link
        self.auth = auth
        self.sessionToken = Keychain.readToken()
        self.accountEmail = defaults.string(forKey: "gogo.accountEmail")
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

        if defaults.object(forKey: "gogo.lockX") != nil { lockX = defaults.double(forKey: "gogo.lockX") }
        if defaults.object(forKey: "gogo.lockY") != nil { lockY = defaults.double(forKey: "gogo.lockY") }
        if defaults.object(forKey: "gogo.lockScale") != nil { lockScale = defaults.double(forKey: "gogo.lockScale") }
        if defaults.object(forKey: "gogo.scooterScale") != nil { scooterScale = defaults.double(forKey: "gogo.scooterScale") }
        if defaults.object(forKey: "gogo.scooterOffsetX") != nil { scooterOffsetX = defaults.double(forKey: "gogo.scooterOffsetX") }
        if defaults.object(forKey: "gogo.scooterOffsetY") != nil { scooterOffsetY = defaults.double(forKey: "gogo.scooterOffsetY") }
        if defaults.object(forKey: "gogo.showBatteryPercent") != nil { showBatteryPercent = defaults.bool(forKey: "gogo.showBatteryPercent") }
        if defaults.object(forKey: "gogo.realWorldRange") != nil { realWorldRangeEnabled = defaults.bool(forKey: "gogo.realWorldRange") }
        if let saved = defaults.string(forKey: "gogo.accent") { accentName = saved }
        if let raw = defaults.data(forKey: "gogo.accentCustom"),
           let components = try? JSONDecoder().decode([Double].self, from: raw),
           components.count == 4 {
            customAccent = Color(.sRGB, red: components[0], green: components[1], blue: components[2], opacity: components[3])
        }
        if let mode = defaults.string(forKey: "gogo.appearance"), let value = AppearanceMode(rawValue: mode) {
            appearanceMode = value
        }
        if defaults.object(forKey: "gogo.showRangeChip") != nil { showRangeChip = defaults.bool(forKey: "gogo.showRangeChip") }
        if defaults.object(forKey: "gogo.autoLock") != nil { autoLockEnabled = defaults.bool(forKey: "gogo.autoLock") }
        if defaults.object(forKey: "gogo.autoUnlock") != nil { autoUnlockOnConnect = defaults.bool(forKey: "gogo.autoUnlock") }
        if let shape = defaults.string(forKey: "gogo.lockShape") { lockShape = shape }
        if defaults.object(forKey: "gogo.scooterImageBorder") != nil { scooterImageBorder = defaults.bool(forKey: "gogo.scooterImageBorder") }
        if defaults.object(forKey: "gogo.scooterImageRounded") != nil { scooterImageRounded = defaults.bool(forKey: "gogo.scooterImageRounded") }
        backgroundImageData = try? Data(contentsOf: Self.backgroundURL)
        if let treatment = defaults.string(forKey: "gogo.bgTreatment"), let value = BackgroundTreatment(rawValue: treatment) {
            backgroundTreatment = value
        }
        if defaults.object(forKey: "gogo.bgBlur") != nil { backgroundBlurAmount = defaults.double(forKey: "gogo.bgBlur") }
        if defaults.object(forKey: "gogo.bgDim") != nil { backgroundDimAmount = defaults.double(forKey: "gogo.bgDim") }
        if defaults.object(forKey: "gogo.showTips") != nil { showTips = defaults.bool(forKey: "gogo.showTips") }
        hasAcceptedSafetyNotice = defaults.bool(forKey: "gogo.safetyAccepted")
        if let data = defaults.data(forKey: "gogo.lockZones"),
           let zones = try? JSONDecoder().decode([LockExceptionZone].self, from: data) {
            lockExceptionZones = zones
        }
        observeIntentNotifications()
        Haptics.prepare()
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

    /// Where the custom background is kept (survives relaunches).
    static var backgroundURL: URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("background.jpg")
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
    var isTryingToConnect: Bool { connection == .scanning || connection == .connecting }
    var batteryPercent: Int { snapshot.batteryPercent }
    var isLocked: Bool { snapshot.isLocked }
    var rangeText: String {
        if realWorldRangeEnabled && isConnected {
            return String(format: "%.1f mi", a10Estimate.miles)
        }
        return unit.formattedDistance(kilometers: snapshot.rangeKilometers)
    }

    /// Live A10 range estimate (miles) for the current battery + gear, with the
    /// current trip's climb fed into the hill penalty.
    var a10Estimate: A10RangeEstimator.Estimate {
        A10RangeEstimator.estimate(
            batteryPercent: Double(batteryPercent),
            gear: snapshot.gear,
            elevationGainMeters: TripRecorder.shared.currentTripElevationGainMeters
        )
    }

    /// Live accent color for the selected appearance.
    var accentColor: Color { customAccent ?? AccentPalette.color(named: accentName) }

    /// The color scheme the whole app should use (nil = follow the system).
    var preferredColorScheme: ColorScheme? { appearanceMode.colorScheme }
    var odometerText: String { unit.formattedDistance(kilometers: snapshot.odometerKilometers) }
    var rideTimeText: String { unit.formattedRideTime(seconds: snapshot.rideTimeSeconds) }

    // MARK: Lifecycle

    func start() async {
        await restoreSession()
        guard !needsLogin else { return }

        // Previews / tests inject a link directly; connect it as-is.
        if let injectedLink {
            attach(injectedLink)
            await injectedLink.connect()
            try? await injectedLink.send(.firmware)
            await injectedLink.requestGroup(2)
            await injectedLink.requestGroup(1)
            return
        }
        guard !isDemoMode else { return }
        startAutoPairing()
    }

    /// Real CoreBluetooth transport.
    func connectBluetooth(identifier: UUID?, mac suppliedMAC: String? = nil) async {
        link?.disconnect()
        usesBluetooth = true
        if let identifier {
            defaults.set(identifier.uuidString, forKey: "gogo.pairedPeripheral")
        }
        if let suppliedMAC, !suppliedMAC.isEmpty {
            setPairedMAC(suppliedMAC)
        }
        let mac = suppliedMAC ?? defaults.string(forKey: "gogo.pairedMAC")
        let advertisedName = defaults.string(forKey: "gogo.scooterBluetoothName")
        let bluetooth = BluetoothScooterLink(
            identifier: identifier,
            mac: mac,
            targetName: advertisedName,
            serviceUUID: defaults.string(forKey: "gogo.bleServiceUUID"),
            notifyUUID: defaults.string(forKey: "gogo.bleNotifyUUID"),
            writeUUID: defaults.string(forKey: "gogo.bleWriteUUID")
        )
        bluetooth.onResolved = { [weak self] resolved, discoveredMAC in
            guard let self else { return }
            self.defaults.set(resolved.uuidString, forKey: "gogo.pairedPeripheral")
            if let discoveredMAC {
                self.defaults.set(discoveredMAC, forKey: "gogo.pairedMAC")
            }
        }
        bluetooth.onRSSI = { [weak self] rssi in
            self?.handleRSSI(rssi)
        }
        attach(bluetooth)
        await bluetooth.connect()
    }

    /// MAC from the account, the advertisement, or manual entry; v1 framing needs it.
    func setPairedMAC(_ mac: String?) {
        let hex = (mac ?? "").uppercased().filter { $0.isHexDigit }
        guard !hex.isEmpty else {
            defaults.removeObject(forKey: "gogo.pairedMAC")
            return
        }
        guard hex.count == 12 else { return }  // ignore partial input
        let pairs = stride(from: 0, to: 12, by: 2).map { offset -> String in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            let end = hex.index(start, offsetBy: 2)
            return String(hex[start..<end])
        }
        defaults.set(pairs.joined(separator: ":"), forKey: "gogo.pairedMAC")
    }

    /// MAC used for v1 framing (from the account or entered by the user).
    var pairedMAC: String? { defaults.string(forKey: "gogo.pairedMAC") }

    /// Advertised Bluetooth name the app should search for (from nRF Connect).
    var scooterBluetoothName: String? { defaults.string(forKey: "gogo.scooterBluetoothName") }

    func setScooterBluetoothName(_ name: String?) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            defaults.removeObject(forKey: "gogo.scooterBluetoothName")
        } else {
            defaults.set(trimmed, forKey: "gogo.scooterBluetoothName")
        }
    }

    /// Optional per-model GATT UUIDs (the vendor's `BleUUID`); nil = auto-detect.
    var bleServiceUUID: String? { defaults.string(forKey: "gogo.bleServiceUUID") }
    var bleNotifyUUID: String? { defaults.string(forKey: "gogo.bleNotifyUUID") }
    var bleWriteUUID: String? { defaults.string(forKey: "gogo.bleWriteUUID") }

    func setBLEServiceUUID(_ value: String?) { saveOptional(value, key: "gogo.bleServiceUUID") }
    func setBLENotifyUUID(_ value: String?) { saveOptional(value, key: "gogo.bleNotifyUUID") }
    func setBLEWriteUUID(_ value: String?) { saveOptional(value, key: "gogo.bleWriteUUID") }

    private func saveOptional(_ value: String?, key: String) {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            defaults.removeObject(forKey: key)
        } else {
            defaults.set(trimmed, forKey: key)
        }
    }

    // MARK: Account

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
        show("Signed in as \(session.email)")

        await loadAccountData(token: session.token)
        startAutoPairing()
    }

    func signOut() {
        sessionToken = nil
        Keychain.deleteToken()
        accountEmail = nil
        account.wipeCache()
        defaults.removeObject(forKey: "gogo.accountEmail")
        stop()
        show("Signed out — session and cached API data wiped")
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
            // Offline / rate limited / API changed: keep the token and fall back
            // to the cached profile + scooter so BLE keeps working.
            applyCachedAccount()
        }
    }

    /// Uses the cached profile + scooter list (no network, no tokens).
    private func applyCachedAccount() {
        if accountEmail == nil, let email = account.cachedUser()?.email, !email.isEmpty {
            accountEmail = email
        }
        if let scooters = account.cachedScooters(), !scooters.isEmpty {
            applyAccountScooters(scooters)
            lastError = AccountError.offline.localizedDescription
        }
    }

    private func loadAccountData(token: String) async {
        do {
            _ = try await account.user(token: token)
            applyAccountScooters(try await account.scooters(token: token))
        } catch let error as AccountError where error.isUnauthorised {
            signOut()
        } catch {
            applyCachedAccount()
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
        await connectBluetooth(identifier: scooter.id, mac: scooter.mac)
    }

    func unpair() {
        stopPairingScan()
        autoPairTask?.cancel()
        autoPairTask = nil
        defaults.removeObject(forKey: "gogo.pairedPeripheral")
        defaults.removeObject(forKey: "gogo.pairedMAC")
        link?.disconnect()
        usesBluetooth = false
    }

    // MARK: Demo mode

    /// Accepts the first-launch safety + account-risk warning.
    func acceptSafetyNotice() {
        hasAcceptedSafetyNotice = true
        defaults.set(true, forKey: "gogo.safetyAccepted")
        Haptics.success()
    }

    /// Attaches the in-memory scooter so the app can be explored signed-out.
    func startDemo() {
        autoPairTask?.cancel()
        autoPairTask = nil
        usesBluetooth = false
        isDemoMode = true
        let demo = DemoScooterLink()
        attach(demo)
        Task {
            await demo.connect()
            await demo.requestGroup(2)
            await demo.requestGroup(1)
        }
        Haptics.success()
        show("Demo scooter connected")
    }

    /// Leaves demo mode; returns to the sign-in gate or real hardware.
    func exitDemo() {
        guard isDemoMode else { return }
        isDemoMode = false
        link?.disconnect()
        link = nil
        connection = .disconnected
        snapshot = ScooterSnapshot(name: defaults.string(forKey: "gogo.scooterName") ?? "My Scooter")
        Haptics.tap()
        show("Demo mode off")
        if isSignedIn { startAutoPairing() }
    }

    // MARK: Tips

    var currentTip: String {
        guard !ScooterTips.tips.isEmpty else { return "" }
        return ScooterTips.tips[tipIndex % ScooterTips.tips.count]
    }

    func nextTip() {
        guard !ScooterTips.tips.isEmpty else { return }
        tipIndex = (tipIndex + 1) % ScooterTips.tips.count
        Haptics.select()
    }

    func setShowTips(_ show: Bool) {
        showTips = show
        defaults.set(show, forKey: "gogo.showTips")
        Haptics.tap()
    }

    // MARK: Auto-lock exceptions

    func addLockExceptionHere(named name: String = "Home") {
        guard let coordinate = TripRecorder.shared.lastLocation?.coordinate else {
            show("No GPS fix yet — open Trips once to get one.")
            Haptics.warning()
            return
        }
        lockExceptionZones.append(
            LockExceptionZone(name: name, latitude: coordinate.latitude, longitude: coordinate.longitude)
        )
        saveZones()
        Haptics.success()
        show("Auto lock paused at \(name)")
    }

    func removeLockException(_ zone: LockExceptionZone) {
        lockExceptionZones.removeAll { $0.id == zone.id }
        saveZones()
        Haptics.tap()
    }

    private func saveZones() {
        if let data = try? JSONEncoder().encode(lockExceptionZones) {
            defaults.set(data, forKey: "gogo.lockZones")
        }
    }

    /// True when the phone is standing inside a no-auto-lock zone.
    func isInLockExceptionZone() -> Bool {
        guard !lockExceptionZones.isEmpty, let location = TripRecorder.shared.lastLocation else { return false }
        return lockExceptionZones.contains { zone in
            CLLocation(latitude: zone.latitude, longitude: zone.longitude).distance(from: location) <= zone.radiusMeters
        }
    }

    // MARK: Live-activity intents

    private var intentObservers: [NSObjectProtocol] = []

    private func observeIntentNotifications() {
        let center = NotificationCenter.default
        intentObservers.append(center.addObserver(
            forName: .gogoIntentToggleLock, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.toggleLock() }
        })
        intentObservers.append(center.addObserver(
            forName: .gogoIntentSetGear, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.object as? Int, let gear = Gear(rawValue: raw) else { return }
            Task { @MainActor in await self?.setGear(gear) }
        })
    }

    private func attach(_ newLink: ScooterLink) {
        link = newLink
        newLink.onState = { [weak self] state in
            guard let self else { return }
            self.connection = state
            switch state {
            case .failed(let reason):
                if self.lastConnectionError != reason {
                    self.show(reason)
                    self.lastConnectionError = reason
                    ErrorReporter.shared.record(reason, context: ["phase": "connect"])
                }
            case .connected:
                self.lastConnectionError = nil
                self.startLiveActivity()
                // Arm the proximity unlock: the next strong RSSI sample (the
                // phone is right next to the scooter) unlocks it.
                self.unlockArmed = self.snapshot.isLocked
                self.lastRSSI = nil
            case .disconnected:
                self.endLiveActivity()
            default:
                break
            }
        }
        newLink.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    func stop() {
        autoPairTask?.cancel()
        autoPairTask = nil
        lastConnectionError = nil
        endLiveActivity()
        link?.disconnect()
        connection = .disconnected
    }

    private var savedPeripheralIdentifier: UUID? {
        defaults.string(forKey: "gogo.pairedPeripheral").flatMap(UUID.init(uuidString:))
    }

    /// Keeps trying to reach the scooter until it connects, mirroring the
    /// official app's `connectInterval` poll. Cancelled on sign-out/unpair.
    func startAutoPairing() {
        autoPairTask?.cancel()
        autoPairTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                if self.connection.isConnected {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    continue
                }
                await self.connectBluetooth(identifier: self.savedPeripheralIdentifier)
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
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
        if let value = update.speedKph {
            snapshot.speedKph = value
            TripRecorder.shared.noteSpeed(value)
        }
        if let value = update.gear { snapshot.gear = value }
        if let value = update.isLocked {
            let changed = value != snapshot.isLocked
            snapshot.isLocked = value
            if changed { updateLiveActivity() }
        }
        if let value = update.headlightOn { snapshot.headlightOn = value }
        if let value = update.cruiseOn { snapshot.cruiseOn = value }
        if let value = update.moodLightOn { snapshot.moodLightOn = value }
        if let value = update.zeroStartEnabled { snapshot.zeroStartEnabled = value }
        if let value = update.regen { snapshot.regen = value }
        if let value = update.scooterUnit { snapshot.scooterUnit = value }
        if let value = update.speedLimitsKph, value.count == 3 { snapshot.speedLimitsKph = value }
        if let value = update.autoPowerOffIndex { snapshot.autoPowerOffEnabled = value != 0 }
        if update.batteryPercent != nil || update.gear != nil {
            updateLiveActivity()
        }
    }

    // MARK: Actions

    func toggleLock() async {
        let next = !snapshot.isLocked
        snapshot.isLocked = next
        await perform({ try await $0.send(.lock(next)) }, success: next ? "Locked" : "Unlocked") { [weak self] in
            self?.snapshot.isLocked = !next
        }
        updateLiveActivity()
    }

    func lock() async {
        guard !snapshot.isLocked else { return }
        snapshot.isLocked = true
        await perform({ try await $0.send(.lock(true)) }, success: "Locked") { [weak self] in
            self?.snapshot.isLocked = false
        }
        updateLiveActivity()
    }

    func unlock() async {
        guard snapshot.isLocked else { return }
        snapshot.isLocked = false
        await perform({ try await $0.send(.lock(false)) }, success: "Unlocked") { [weak self] in
            self?.snapshot.isLocked = true
        }
        updateLiveActivity()
    }

    func cycleGear() async {
        let next = snapshot.gear.cycle
        let previous = snapshot.gear
        snapshot.gear = next
        await perform({ try await $0.send(.gear(next)) }, success: "Gear \(next.label)") { [weak self] in
            self?.snapshot.gear = previous
        }
    }

    /// Sets a specific gear (used by the Live Activity buttons).
    func setGear(_ gear: Gear) async {
        guard gear != snapshot.gear else { return }
        let previous = snapshot.gear
        snapshot.gear = gear
        await perform({ try await $0.send(.gear(gear)) }, success: "Gear \(gear.label)") { [weak self] in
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

    func setCruise(_ on: Bool) async {
        snapshot.cruiseOn = on
        await perform(
            { try await $0.send(.cruise(on)) },
            success: on ? "Cruise control enabled" : "Cruise control disabled"
        ) { [weak self] in
            self?.snapshot.cruiseOn = !on
        }
    }

    func setMoodLight(_ on: Bool) async {
        snapshot.moodLightOn = on
        await perform(
            { try await $0.send(.moodLight(on)) },
            success: on ? "Ambient lighting enabled" : "Ambient lighting disabled"
        ) { [weak self] in
            self?.snapshot.moodLightOn = !on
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

    /// Per-gear speed limit (`[3, gear, km/h]`); reads the stored limits back.
    func setSpeedLimit(gear: Gear, kmh: Int) async {
        let previous = snapshot.speedLimitsKph
        var limits = snapshot.speedLimitsKph.count == 3 ? snapshot.speedLimitsKph : [3, 9, 14]
        let index = max(0, min(2, gear.rawValue - 1))
        limits[index] = max(1, min(40, kmh))
        snapshot.speedLimitsKph = limits

        let ok = await perform(
            { try await $0.send(.speedLimit(gear: gear, kmh: limits[index])) },
            success: "Gear \(gear.label) limit: \(limits[index]) km/h"
        ) { [weak self] in
            if let previous { self?.snapshot.speedLimitsKph = previous }
        }
        if ok { await link?.requestGroup(3) }
    }

    /// Auto power-off (item 13, on/off — timeout is firmware-defined).
    func setAutoPowerOff(_ on: Bool) async {
        snapshot.autoPowerOffEnabled = on
        await perform(
            { try await $0.send(.autoPowerOff(on)) },
            success: on ? "Auto power-off enabled" : "Auto power-off disabled"
        ) { [weak self] in
            self?.snapshot.autoPowerOffEnabled = !on
        }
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

    // MARK: Layout customization

    func setLockPosition(x: Double, y: Double) {
        lockX = min(1, max(0, x))
        lockY = min(1, max(0, y))
        defaults.set(lockX, forKey: "gogo.lockX")
        defaults.set(lockY, forKey: "gogo.lockY")
    }

    func setLockScale(_ scale: Double) {
        lockScale = min(2.0, max(0.5, scale))
        defaults.set(lockScale, forKey: "gogo.lockScale")
    }

    func setScooterScale(_ scale: Double) {
        scooterScale = min(2.5, max(0.4, scale))
        defaults.set(scooterScale, forKey: "gogo.scooterScale")
    }

    func setScooterOffset(x: Double, y: Double) {
        scooterOffsetX = min(300, max(-300, x))
        scooterOffsetY = min(300, max(-300, y))
        defaults.set(scooterOffsetX, forKey: "gogo.scooterOffsetX")
        defaults.set(scooterOffsetY, forKey: "gogo.scooterOffsetY")
    }

    func resetLayout() {
        lockX = 0.62; lockY = 0.50; lockScale = 1.0
        scooterScale = 1.0; scooterOffsetX = 0; scooterOffsetY = 0
        for key in ["gogo.lockX", "gogo.lockY", "gogo.lockScale",
                    "gogo.scooterScale", "gogo.scooterOffsetX", "gogo.scooterOffsetY"] {
            defaults.removeObject(forKey: key)
        }
        show("Dashboard layout reset")
    }

    // MARK: Battery display

    /// Shows or hides the numeric percentage next to the battery icon.
    func setShowBatteryPercent(_ show: Bool) {
        showBatteryPercent = show
        defaults.set(show, forKey: "gogo.showBatteryPercent")
    }

    // MARK: Real-world range (A10)

    func setRealWorldRange(_ enabled: Bool) {
        realWorldRangeEnabled = enabled
        defaults.set(enabled, forKey: "gogo.realWorldRange")
    }

    // MARK: Appearance

    func setAccent(_ name: String) {
        accentName = name
        customAccent = nil
        defaults.set(name, forKey: "gogo.accent")
        defaults.removeObject(forKey: "gogo.accentCustom")
        show("Accent color saved")
    }

    /// Stores any color chosen with the system color picker.
    func setAccentCustom(_ color: Color) {
        customAccent = color
        var components: [Double] = []
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
            components = [Double(r), Double(g), Double(b), Double(a)]
        }
        if let data = try? JSONEncoder().encode(components) {
            defaults.set(data, forKey: "gogo.accentCustom")
        }
    }

    func setAppearance(_ mode: AppearanceMode) {
        appearanceMode = mode
        defaults.set(mode.rawValue, forKey: "gogo.appearance")
    }

    func setShowRangeChip(_ show: Bool) {
        showRangeChip = show
        defaults.set(show, forKey: "gogo.showRangeChip")
    }

    // MARK: Security

    func setAutoLock(_ enabled: Bool) {
        autoLockEnabled = enabled
        defaults.set(enabled, forKey: "gogo.autoLock")
    }

    func setAutoUnlock(_ enabled: Bool) {
        autoUnlockOnConnect = enabled
        defaults.set(enabled, forKey: "gogo.autoUnlock")
    }

    /// Called with every RSSI sample while connected.
    ///
    /// Auto-lock: a few weak reads lock the scooter as you walk away.
    /// Auto-unlock: when the scooter is locked and the signal recovers to a
    /// strong level, it unlocks — even if the connection never dropped.
    func handleRSSI(_ rssi: Int) {
        defer { lastRSSI = rssi }
        guard isConnected else {
            lowRSSICount = 0
            unlockArmed = false
            lastRSSI = nil
            return
        }

        if autoLockEnabled, !snapshot.isLocked, !isInLockExceptionZone() {
            if rssi < -80 {
                lowRSSICount += 1
                if lowRSSICount >= 3 {
                    lowRSSICount = 0
                    unlockArmed = true
                    Task { await lock() }
                }
            } else {
                lowRSSICount = 0
            }
        }

        guard autoUnlockOnConnect, snapshot.isLocked else { return }
        if rssi < -80 {
            // The scooter is away while locked: arm the recovery.
            unlockArmed = true
        } else if unlockArmed, rssi >= -60 {
            // Two factors: still connected AND the signal got higher.
            let improved = lastRSSI.map { rssi > $0 } ?? true
            guard improved else { return }
            unlockArmed = false
            Task { await unlock() }
        }
    }

    // MARK: Hero style

    func setLockShape(_ shape: String) {
        lockShape = shape
        defaults.set(shape, forKey: "gogo.lockShape")
    }

    func setScooterImageBorder(_ on: Bool) {
        scooterImageBorder = on
        defaults.set(on, forKey: "gogo.scooterImageBorder")
    }

    func setScooterImageRounded(_ on: Bool) {
        scooterImageRounded = on
        defaults.set(on, forKey: "gogo.scooterImageRounded")
    }

    // MARK: Background

    func setBackgroundImage(_ data: Data) {
        // Crop to the screen's aspect ratio first so the wallpaper fills the
        // screen without stretching across the UI.
        let cropped = Self.cropToScreenAspect(data)
        let normalized = Self.normalizedJPEG(cropped, maxSide: 1600) ?? cropped
        backgroundImageData = normalized
        try? normalized.write(to: Self.backgroundURL, options: .atomic)
        Haptics.success()
        show("Background saved")
    }

    /// Removes the custom wallpaper entirely.
    func clearBackgroundImage() {
        backgroundImageData = nil
        try? FileManager.default.removeItem(at: Self.backgroundURL)
        Haptics.tap()
        show("Wallpaper removed")
    }

    func setBackgroundTreatment(_ treatment: BackgroundTreatment) {
        backgroundTreatment = treatment
        defaults.set(treatment.rawValue, forKey: "gogo.bgTreatment")
    }

    func setBackgroundBlur(_ amount: Double) {
        backgroundBlurAmount = amount
        defaults.set(amount, forKey: "gogo.bgBlur")
    }

    func setBackgroundDim(_ amount: Double) {
        backgroundDimAmount = amount
        defaults.set(amount, forKey: "gogo.bgDim")
    }

    /// Center-crops the image so its aspect matches the device screen.
    private static func cropToScreenAspect(_ data: Data) -> Data {
        guard let image = UIImage(data: data),
              image.size.width > 0, image.size.height > 0 else { return data }
        let screen = UIScreen.main.bounds.size
        guard screen.width > 0, screen.height > 0 else { return data }
        let target = screen.height / screen.width
        let current = image.size.height / image.size.width
        guard abs(current - target) > 0.02 else { return data }

        var rect: CGRect
        if current > target {
            let height = image.size.width * target
            rect = CGRect(x: 0, y: (image.size.height - height) / 2, width: image.size.width, height: height)
        } else {
            let width = image.size.height / target
            rect = CGRect(x: (image.size.width - width) / 2, y: 0, width: width, height: image.size.height)
        }
        guard let cropped = image.cgImage?.cropping(to: rect) else { return data }
        let result = UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
        return result.jpegData(compressionQuality: 0.85) ?? data
    }

    // MARK: Live Activity

    private func activityState() -> ScooterActivityAttributes.ContentState {
        ScooterActivityAttributes.ContentState(
            isLocked: snapshot.isLocked,
            scooterName: snapshot.name,
            batteryPercent: batteryPercent,
            gearLabel: snapshot.gear.label
        )
    }

    func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        endLiveActivity()
        let attributes = ScooterActivityAttributes(scooterName: snapshot.name)
        liveActivity = try? Activity.request(
            attributes: attributes,
            content: .init(state: activityState(), staleDate: nil)
        )
    }

    func updateLiveActivity() {
        guard let liveActivity else { return }
        let state = activityState()
        Task { await liveActivity.update(.init(state: state, staleDate: nil)) }
    }

    func endLiveActivity() {
        guard let liveActivity else { return }
        Task { await liveActivity.end(nil, dismissalPolicy: .immediate) }
        self.liveActivity = nil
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
        // Hardware safety: never write to the controller while the scooter moves.
        guard snapshot.speedKph <= 0.5 else {
            lastError = "Stop the scooter first — settings can't be changed while it's moving."
            Haptics.error()
            rollback()
            return false
        }
        guard let link, isConnected else {
            lastError = ScooterError.notConnected.localizedDescription
            rollback()
            return false
        }
        isBusy = true
        defer { isBusy = false }
        do {
            try await action(link)
            Haptics.success()
            show(success)
            return true
        } catch {
            lastError = error.localizedDescription
            Haptics.error()
            ErrorReporter.shared.record(error.localizedDescription, context: ["phase": "control", "status": success])
            rollback()
            return false
        }
    }
}

