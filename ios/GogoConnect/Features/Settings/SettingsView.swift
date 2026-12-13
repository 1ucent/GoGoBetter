import SwiftUI
import PhotosUI
import GogoKit

struct SettingsView: View {
    @Environment(ScooterStore.self) private var store

    @State private var nameDraft = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var backgroundItem: PhotosPickerItem?
    @State private var showPairing = false
    @State private var macDraft = ""
    @State private var deviceNameDraft = ""
    @State private var serviceUUIDDraft = ""
    @State private var notifyUUIDDraft = ""
    @State private var writeUUIDDraft = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Tokens.Space.s18) {
                header

                section("Scooter") {
                    nameRow
                    rowDivider
                    photoRow
                }

                section("Riding") {
                    speedLimitRow
                    rowDivider
                    zeroStartRow
                    rowDivider
                    regenRow
                    rowDivider
                    cruiseRow
                    rowDivider
                    moodLightRow
                    rowDivider
                    autoPowerOffRow
                }

                section("Range") {
                    realRangeRow
                }

                section("Dashboard") {
                    lockShapeRow
                    rowDivider
                    scooterImageStyleRow
                }

                section("Security") {
                    autoLockRow
                    rowDivider
                    autoUnlockRow
                }

                LockZonesSettingsSection()

                section("App") {
                    themeRow
                    rowDivider
                    accentRow
                    rowDivider
                    backgroundRow
                    rowDivider
                    unitRow
                    rowDivider
                    batteryRow
                    rowDivider
                    rangeChipRow
                    rowDivider
                    tipsRow
                    rowDivider
                    layoutResetRow
                }

                AIAdvisorSettingsSection()

                DiagnosticsSettingsSection()

                section("Scooter connection") {
                    pairingRow
                    rowDivider
                    syncRow
                }

                section("Advanced") {
                    deviceNameRow
                    rowDivider
                    macRow
                    rowDivider
                    uuidRow
                }

                Text("Changes are written to the scooter over Bluetooth (zero start, regenerative mode, units) or saved on this iPhone (name, photo). Values are read back from the controller every time it connects.")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textFaint)
                    .padding(.horizontal, Tokens.Space.s4)
                    .padding(.top, Tokens.Space.s2)
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.top, Tokens.Space.s12)
            .padding(.bottom, Tokens.Space.s24)
        }
        .background(AppBackground())
        .onAppear {
            nameDraft = store.snapshot.name
            macDraft = store.pairedMAC ?? ""
            deviceNameDraft = store.scooterBluetoothName ?? ""
            serviceUUIDDraft = store.bleServiceUUID ?? ""
            notifyUUIDDraft = store.bleNotifyUUID ?? ""
            writeUUIDDraft = store.bleWriteUUID ?? ""
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.setScooterImage(data)
                }
            }
        }
        .onChange(of: backgroundItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.setBackgroundImage(data)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            Text("Settings")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Tokens.Colors.text)
            Text(store.connectionStatusText)
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(store.isConnected ? Tokens.Colors.green : Tokens.Colors.textFaint)
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(title.uppercased())
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(Tokens.Colors.textFaint)
                .padding(.leading, Tokens.Space.s6)

            VStack(spacing: 0) { content() }
                .glassSurface(cornerRadius: Tokens.Radii.card)
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Tokens.Colors.strokeSoft)
            .frame(height: 1)
            .padding(.leading, Tokens.Space.s14)
    }

    // MARK: Rows

    private var nameRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "label", title: "Scooter name")
            TextField("Scooter name", text: $nameDraft)
                .multilineTextAlignment(.trailing)
                .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
                .submitLabel(.done)
                .onSubmit { store.rename(nameDraft) }
        }
        .padding(Tokens.Space.s14)
    }

    private var photoRow: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "image", title: "Custom scooter image")
                Spacer()
                Text(store.scooterImageData == nil ? "Choose" : "Change")
                    .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                    .foregroundStyle(store.accentColor)
            MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
            }
            .padding(Tokens.Space.s14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var speedLimitRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            rowLabel(icon: "speed", title: "Gear speed limits")
                .padding(.horizontal, Tokens.Space.s14)
                .padding(.top, Tokens.Space.s14)

            ForEach(Gear.allCases, id: \.self) { gear in
                let index = gear.rawValue - 1
                let current = store.snapshot.speedLimitsKph.indices.contains(index)
                    ? store.snapshot.speedLimitsKph[index] : 9
                HStack(spacing: Tokens.Space.s12) {
                    Text("Gear \(gear.label)")
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.textDim)
                        .frame(width: 56, alignment: .leading)
                    Spacer()
                    Text("\(current) km/h")
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Tokens.Colors.text)
                    Stepper("", value: Binding(
                        get: { current },
                        set: { newValue in Task { await store.setSpeedLimit(gear: gear, kmh: newValue) } }
                    ), in: 1...25)
                    .labelsHidden()
                }
                .padding(.horizontal, Tokens.Space.s14)
            }

            Text("One limit per gear, written to the controller and read back shortly after. Speed limiting is blocked while the scooter is moving.")
                .font(.system(size: Tokens.Fonts.micro))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Tokens.Space.s14)
                .padding(.bottom, Tokens.Space.s14)
        }
    }

    private var autoPowerOffRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "timer", title: "Auto power-off")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.snapshot.autoPowerOffEnabled },
                set: { value in Task { await store.setAutoPowerOff(value) } }
            ))
            .labelsHidden()
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var zeroStartRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "bolt", title: "Zero start")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.snapshot.zeroStartEnabled },
                set: { value in Task { await store.setZeroStart(value) } }
            ))
            .labelsHidden()
            .tint(Tokens.Colors.blue)
        }
        .padding(Tokens.Space.s14)
    }

    private var regenRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            rowLabel(icon: "autorenew", title: "Regenerative mode")
            GlassSegmented(
                options: RegenLevel.allCases,
                selection: store.snapshot.regen,
                label: { $0.title },
                accent: store.accentColor
            ) { level in
                Task { await store.setRegen(level) }
            }
        }
        .padding(Tokens.Space.s14)
    }

    private var cruiseRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "explore", title: "Cruise control")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.snapshot.cruiseOn },
                set: { value in Task { await store.setCruise(value) } }
            ))
            .labelsHidden()
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var moodLightRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "lightbulb", title: "Ambient lighting")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.snapshot.moodLightOn },
                set: { value in Task { await store.setMoodLight(value) } }
            ))
            .labelsHidden()
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var unitRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            rowLabel(icon: "straighten", title: "Units")
            GlassSegmented(
                options: UnitSystem.allCases,
                selection: store.unit,
                label: { $0 == .imperial ? "Imperial (mi)" : "Metric (km)" },
                accent: store.accentColor
            ) { unit in
                Task { await store.setUnit(unit) }
            }
        }
        .padding(Tokens.Space.s14)
    }

    private var accentRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            rowLabel(icon: "palette", title: "Accent color")
            HStack(spacing: Tokens.Space.s12) {
                ForEach(AccentPalette.options, id: \.self) { name in
                    Button {
                        store.setAccent(name)
                    } label: {
                        Circle()
                            .fill(AccentPalette.color(named: name))
                            .frame(width: 30, height: 30)
                            .overlay {
                                if store.customAccent == nil, store.accentName == name {
                                    Circle().strokeBorder(Tokens.Colors.text, lineWidth: 2)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }

                ColorPicker("", selection: Binding(
                    get: { store.customAccent ?? AccentPalette.color(named: store.accentName) },
                    set: { store.setAccentCustom($0) }
                ), supportsOpacity: false)
                .labelsHidden()
                .overlay {
                    Circle()
                        .strokeBorder(store.customAccent == nil ? Tokens.Colors.stroke : Tokens.Colors.text, lineWidth: 2)
                        .frame(width: 36, height: 36)
                        .allowsHitTesting(false)
                }
            }
        }
        .padding(Tokens.Space.s14)
    }

    private var themeRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            rowLabel(icon: "dark_mode", title: "Appearance")
            GlassSegmented(
                options: AppearanceMode.allCases,
                selection: store.appearanceMode,
                label: { $0.title },
                accent: store.accentColor
            ) { mode in
                store.setAppearance(mode)
            }
        }
        .padding(Tokens.Space.s14)
    }

    private var backgroundRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            PhotosPicker(selection: $backgroundItem, matching: .images) {
                HStack(spacing: Tokens.Space.s12) {
                    rowLabel(icon: "wallpaper", title: "App background")
                    Spacer()
                    Text(store.backgroundImageData == nil ? "Choose" : "Change")
                        .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                    MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
                }
                .padding(.horizontal, Tokens.Space.s14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if store.backgroundImageData != nil {
                rowDivider

                Button {
                    store.clearBackgroundImage()
                } label: {
                    HStack(spacing: Tokens.Space.s12) {
                        rowLabel(icon: "delete", title: "Remove wallpaper")
                        Spacer()
                        MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
                    }
                    .padding(.horizontal, Tokens.Space.s14)
                    .padding(.vertical, Tokens.Space.s12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                rowDivider

                GlassSegmented(
                    options: BackgroundTreatment.allCases,
                    selection: store.backgroundTreatment,
                    label: { $0.title },
                    accent: store.accentColor
                ) { treatment in
                    store.setBackgroundTreatment(treatment)
                }
                .padding(.horizontal, Tokens.Space.s14)
                .padding(.top, Tokens.Space.s10)

                if store.backgroundTreatment == .blur {
                    HStack(spacing: Tokens.Space.s12) {
                        Text("Blur amount")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                            .foregroundStyle(Tokens.Colors.textDim)
                        Slider(value: Binding(
                            get: { store.backgroundBlurAmount },
                            set: { store.setBackgroundBlur($0) }
                        ), in: 0...40)
                        Text("\(Int(store.backgroundBlurAmount))")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Tokens.Colors.text)
                            .frame(width: 30, alignment: .trailing)
                    }
                    .padding(.horizontal, Tokens.Space.s14)
                } else {
                    HStack(spacing: Tokens.Space.s12) {
                        Text("Dim amount")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                            .foregroundStyle(Tokens.Colors.textDim)
                        Slider(value: Binding(
                            get: { store.backgroundDimAmount },
                            set: { store.setBackgroundDim($0) }
                        ), in: 0...0.95)
                        Text("\(Int(store.backgroundDimAmount * 100))%")
                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Tokens.Colors.text)
                            .frame(width: 40, alignment: .trailing)
                    }
                    .padding(.horizontal, Tokens.Space.s14)
                }
            }
        }
        .padding(.vertical, Tokens.Space.s14)
    }

    private var lockShapeRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            rowLabel(icon: "lock", title: "Lock shape")
            GlassSegmented(
                options: LockShape.allCases,
                selection: LockShape(rawValue: store.lockShape) ?? .circle,
                label: { $0.title },
                accent: store.accentColor
            ) { shape in
                store.setLockShape(shape.rawValue)
            }
        }
        .padding(Tokens.Space.s14)
    }

    private var scooterImageStyleRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            rowLabel(icon: "image", title: "Scooter image style")
            Toggle(isOn: Binding(
                get: { store.scooterImageRounded },
                set: { store.setScooterImageRounded($0) }
            )) {
                Text("Rounded corners")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textDim)
            }
            .tint(store.accentColor)
            Toggle(isOn: Binding(
                get: { store.scooterImageBorder },
                set: { store.setScooterImageBorder($0) }
            )) {
                Text("Border")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textDim)
            }
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var autoLockRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "lock", title: "Auto lock when away")
                Spacer()
                Toggle("", isOn: Binding(
                    get: { store.autoLockEnabled },
                    set: { store.setAutoLock($0) }
                ))
                .labelsHidden()
                .tint(store.accentColor)
            }
            Text("Locks the scooter automatically when you walk away from it (Bluetooth signal drops).")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s14)
    }

    private var autoUnlockRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "lock_open", title: "Auto unlock nearby")
                Spacer()
                Toggle("", isOn: Binding(
                    get: { store.autoUnlockOnConnect },
                    set: { store.setAutoUnlock($0) }
                ))
                .labelsHidden()
                .tint(store.accentColor)
            }
            Text("Unlocks when you come back: connected and the Bluetooth signal recovers to a strong level — even if the connection never dropped.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s14)
    }

    private var batteryRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "battery_full", title: "Battery percentage")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.showBatteryPercent },
                set: { store.setShowBatteryPercent($0) }
            ))
            .labelsHidden()
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var rangeChipRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "route", title: "Show range readout")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.showRangeChip },
                set: { store.setShowRangeChip($0) }
            ))
            .labelsHidden()
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var tipsRow: some View {
        HStack(spacing: Tokens.Space.s12) {
            rowLabel(icon: "lightbulb", title: "Show scooter tips")
            Spacer()
            Toggle("", isOn: Binding(
                get: { store.showTips },
                set: { store.setShowTips($0) }
            ))
            .labelsHidden()
            .tint(store.accentColor)
        }
        .padding(Tokens.Space.s14)
    }

    private var realRangeRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "route", title: "Real-world range (A10)")
                Spacer()
                Toggle("", isOn: Binding(
                    get: { store.realWorldRangeEnabled },
                    set: { store.setRealWorldRange($0) }
                ))
                .labelsHidden()
                .tint(store.accentColor)
            }

            if store.realWorldRangeEnabled {
                VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                    Text(String(format: "≈ %.1f mi remaining", store.a10Estimate.miles))
                        .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.text)
                    Text(
                        "\(store.a10Estimate.modeLabel) · \(String(format: "%.1f", store.a10Estimate.topSpeedMPH)) mph top speed"
                        + (store.a10Estimate.lowBatteryWarning ? " · low battery" : "")
                        + (store.a10Estimate.elevationGainMeters > 0
                            ? " · \(Int(store.a10Estimate.elevationGainMeters)) m climb" : "")
                    )
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(store.a10Estimate.lowBatteryWarning ? Tokens.Colors.yellow : Tokens.Colors.textDim)
                }
            }

            Text("Only accurate for Phantomgogo A10 scooters (36 V · 10.4 Ah · 400 W, 264 lb rider, flat ground). Other models will read wrong.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s14)
    }

    private var deviceNameRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            rowLabel(icon: "badge", title: "Scooter Bluetooth name")
            TextField("e.g. GOGO_A10", text: Binding(
                get: { deviceNameDraft },
                set: { value in
                    deviceNameDraft = value
                    store.setScooterBluetoothName(value)
                }
            ))
            .font(.system(size: Tokens.Fonts.body))
            .autocorrectionDisabled()
            .foregroundStyle(Tokens.Colors.text)

            Text("The name your scooter advertises (see nRF Connect). The app keeps scanning and connects to the device whose name matches this automatically.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s14)
    }

    private var macRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            rowLabel(icon: "dialpad", title: "Scooter MAC address")
            TextField("AA:BB:CC:DD:EE:FF", text: Binding(
                get: { macDraft },
                set: { value in
                    macDraft = value
                    store.setPairedMAC(value)
                }
            ))
            .font(.system(size: Tokens.Fonts.body, design: .monospaced))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .foregroundStyle(Tokens.Colors.text)

            Text("Only needed for encrypted (v1) scooters — iOS can't read the address, so copy it from nRF Connect. Leave blank for plain (v0) scooters.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s14)
    }

    private var uuidRow: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            rowLabel(icon: "settings_input_component", title: "Custom GATT UUIDs")
            uuidField("Service", text: $serviceUUIDDraft, save: store.setBLEServiceUUID)
            uuidField("Notify", text: $notifyUUIDDraft, save: store.setBLENotifyUUID)
            uuidField("Write", text: $writeUUIDDraft, save: store.setBLEWriteUUID)
            Text("Optional. Only if auto-detection picks the wrong service — copy the service, notify and write UUIDs from nRF Connect.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Tokens.Space.s14)
    }

    private func uuidField(_ label: String, text: Binding<String>, save: @escaping (String?) -> Void) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Text(label)
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textFaint)
                .frame(width: 56, alignment: .leading)
            TextField("0000FFF0-0000-1000-8000-00805F9B34FB", text: Binding(
                get: { text.wrappedValue },
                set: { value in
                    text.wrappedValue = value
                    save(value)
                }
            ))
            .font(.system(size: Tokens.Fonts.caption, design: .monospaced))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .foregroundStyle(Tokens.Colors.text)
        }
    }

    private var layoutResetRow: some View {
        Button {
            store.resetLayout()
        } label: {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "tune", title: "Reset dashboard layout")
                Spacer()
                MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
            }
            .padding(Tokens.Space.s14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var syncRow: some View {
        Button {
            Task { await store.syncFromScooter() }
        } label: {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "refresh", title: "Read values from scooter")
                Spacer()
                MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
            }
            .padding(Tokens.Space.s14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var pairingRow: some View {
        Button {
            showPairing = true
        } label: {
            HStack(spacing: Tokens.Space.s12) {
                rowLabel(icon: "bluetooth", title: "Scooter")
                Spacer()
                Text(store.transportLabel)
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textFaint)
            }
            .padding(Tokens.Space.s14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPairing) {
            PairScooterView()
                .presentationDetents([.large])
                .presentationBackground(.clear)
        }
    }

    private func rowLabel(icon: String, title: String) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            MaterialIcon(name: icon, size: 17, color: store.accentColor)
                .frame(width: 22)
            Text(title)
                .font(.system(size: Tokens.Fonts.body, weight: .medium))
                .foregroundStyle(Tokens.Colors.text)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Segmented control

struct GlassSegmented<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let label: (Option) -> String
    var accent: Color = AccentPalette.color(named: "blue")
    let onSelect: (Option) -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    onSelect(option)
                } label: {
                    Text(label(option))
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .foregroundStyle(selected ? Tokens.Colors.bg : Tokens.Colors.textDim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Tokens.Space.s8)
                        .background {
                            if selected {
                                Capsule().fill(accent)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Tokens.Space.s4)
        .background(Capsule().fill(Tokens.Colors.surface))
        .overlay(Capsule().strokeBorder(Tokens.Colors.strokeSoft, lineWidth: 1))
    }
}

#Preview {
    SettingsView().environment(ScooterStore())
}

