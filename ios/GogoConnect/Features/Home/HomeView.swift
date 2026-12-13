import SwiftUI
import UIKit
import GogoKit

struct HomeView: View {
    @Environment(ScooterStore.self) private var store
    @State private var showFaults = false
    @State private var isCustomizing = false
    @State private var activeElement: HeroElement = .lock
    @State private var lockDragStart: CGPoint?
    @State private var scooterDragStart: CGPoint?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                topBar
                hero
                if store.showTips { tipsCard }
                GradientDivider()
                GlassGroup {
                    metrics
                }
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.top, Tokens.Space.s8)
            .padding(.bottom, Tokens.Space.s24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDisabled(isCustomizing)
        .background(AppBackground())
        .sensoryFeedback(.impact(weight: .medium), trigger: store.isLocked)
        .sensoryFeedback(.selection, trigger: store.snapshot.gear)
        .sheet(isPresented: $showFaults) {
            FaultsSheet(faults: store.faults)
                .presentationDetents([.medium, .large])
                .presentationBackground(.clear)
        }
        .overlay(alignment: .bottom) {
            if isCustomizing {
                customizePanel
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: Tokens.Space.s8) {
            GlassIconButton(
                icon: "tune",
                tint: isCustomizing ? store.accentColor : Tokens.Colors.text
            ) {
                isCustomizing.toggle()
            }

            GlassIconButton(
                icon: "notifications",
                tint: store.faults.isEmpty ? Tokens.Colors.text : Tokens.Colors.yellow,
                badge: store.faults.count
            ) {
                showFaults = true
            }

            NamePill(name: store.snapshot.name, dotColor: store.accentColor)
                .frame(maxWidth: 128, alignment: .leading)
                .layoutPriority(1)

            Spacer(minLength: Tokens.Space.s4)

            BluetoothBadge(connected: store.isConnected, pulsing: store.isTryingToConnect)
            BatteryBadge(percent: store.batteryPercent, showPercent: store.showBatteryPercent, connected: store.isConnected)
            if store.showRangeChip {
                RangeLabel(text: store.rangeText)
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let size = CGSize(width: w, height: h)
            ZStack(alignment: .bottomLeading) {
                scooter
                    .scaleEffect(store.scooterScale)
                    .offset(x: store.scooterOffsetX, y: store.scooterOffsetY)
                    .simultaneousGesture(dragGesture(for: .scooter, in: size))

                // Just right of the scooter's stem (stem spans ~29-40% of the artwork).
                LockControl(
                    isLocked: store.isLocked,
                    isBusy: store.isBusy,
                    shape: LockShape(rawValue: store.lockShape) ?? .circle
                ) {
                    if !isCustomizing { Task { await store.toggleLock() } }
                }
                .scaleEffect(store.lockScale)
                .position(x: w * store.lockX, y: h * store.lockY)
                .simultaneousGesture(dragGesture(for: .lock, in: size))
            }
        }
        .frame(height: 320)
        .padding(.top, Tokens.Space.s4)
    }

    private var scooter: some View {
        Group {
            if let custom = store.heroImage {
                Image(uiImage: custom)
                    .resizable()
            } else {
                Image("scooter-hero")
                    .resizable()
            }
        }
        // Size the view to the image's own aspect ratio so the rounded corners
        // and border hug the visible artwork instead of the layout frame.
        .aspectRatio(heroAspect, contentMode: .fit)
        .modifier(ScooterImageStyle(
            border: store.scooterImageBorder,
            rounded: store.scooterImageRounded,
            borderColor: store.accentColor
        ))
        .frame(maxWidth: .infinity)
        .shadow(color: Tokens.Colors.shadow, radius: 26, y: 18)
        .accessibilityHidden(true)
    }

    /// Aspect ratio of the hero artwork (custom photo or the bundled asset).
    private var heroAspect: CGFloat? {
        let size = store.heroImage?.size ?? UIImage(named: "scooter-hero")?.size
        guard let size, size.width > 0, size.height > 0 else { return nil }
        return size.width / size.height
    }

    /// Applies the user's scooter-image style (border + rounded corners).
    struct ScooterImageStyle: ViewModifier {
        let border: Bool
        let rounded: Bool
        let borderColor: Color

        func body(content: Content) -> some View {
            let radius: CGFloat = rounded ? 28 : 0
            if border || rounded {
                content
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .overlay {
                        if border {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(borderColor, lineWidth: 2)
                        }
                    }
            } else {
                content
            }
        }
    }

    private func dragGesture(for element: HeroElement, in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard isCustomizing, activeElement == element else { return }
                switch element {
                case .lock:
                    let start = lockDragStart ?? CGPoint(x: store.lockX, y: store.lockY)
                    lockDragStart = start
                    store.setLockPosition(
                        x: start.x + value.translation.width / size.width,
                        y: start.y + value.translation.height / size.height
                    )
                case .scooter:
                    let start = scooterDragStart ?? CGPoint(x: store.scooterOffsetX, y: store.scooterOffsetY)
                    scooterDragStart = start
                    store.setScooterOffset(
                        x: start.x + value.translation.width,
                        y: start.y + value.translation.height
                    )
                }
            }
            .onEnded { _ in
                lockDragStart = nil
                scooterDragStart = nil
            }
    }

    private var scaleBinding: Binding<Double> {
        Binding(
            get: { activeElement == .lock ? store.lockScale : store.scooterScale },
            set: { value in
                if activeElement == .lock {
                    store.setLockScale(value)
                } else {
                    store.setScooterScale(value)
                }
            }
        )
    }

    private var customizePanel: some View {
        VStack(spacing: Tokens.Space.s12) {
            HStack(spacing: Tokens.Space.s8) {
                Text("Customize dashboard")
                    .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
                Spacer()
                Button("Done") { isCustomizing = false }
                    .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                    .tint(store.accentColor)
            }

            GlassSegmented(
                options: [HeroElement.scooter, .lock],
                selection: activeElement,
                label: { $0 == .scooter ? "Scooter" : "Lock" },
                accent: store.accentColor
            ) { activeElement = $0 }

            HStack(spacing: Tokens.Space.s12) {
                Text("Size")
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.textFaint)
                Slider(value: scaleBinding, in: 0.4...2.5)
                Text("\(Int(scaleBinding.wrappedValue * 100))%")
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Colors.text)
                    .frame(width: 44, alignment: .trailing)
            }

            HStack {
                Text("Drag the scooter or lock to move it.")
                    .font(.system(size: Tokens.Fonts.micro))
                    .foregroundStyle(Tokens.Colors.textFaint)
                Spacer()
                Button("Reset") { store.resetLayout() }
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .tint(store.accentColor)
            }
        }
        .padding(Tokens.Space.s16)
        .glassSurface(cornerRadius: Tokens.Radii.card)
        .padding(.horizontal, Tokens.Space.s20)
        .padding(.bottom, Tokens.Sizes.tabbar + Tokens.Space.s8)
    }

    // MARK: Tips

    private var tipsCard: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s10) {
            MaterialIcon(name: "lightbulb", size: 16, color: store.accentColor)
            VStack(alignment: .leading, spacing: 4) {
                Text("Scooter tip")
                    .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                Text(store.currentTip)
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(spacing: Tokens.Space.s6) {
                Button {
                    store.nextTip()
                } label: {
                    MaterialIcon(name: "chevron_right", size: 16, color: Tokens.Colors.textDim)
                }
                .buttonStyle(.plain)
                Button {
                    store.setShowTips(false)
                } label: {
                    MaterialIcon(name: "close", size: 13, color: Tokens.Colors.textFaint)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Tokens.Space.s14)
        .glassSurface(cornerRadius: Tokens.Radii.chip)
        .padding(.top, Tokens.Space.s8)
    }

    // MARK: Metrics

    private var metrics: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            VStack(spacing: Tokens.Space.s12) {
                MetricCard(icon: "schedule", value: store.rideTimeText, caption: "Total ride time")
                MetricCard(icon: "speed", value: store.odometerText, caption: "Odometer")
            }

            VStack(spacing: Tokens.Space.s12) {
                MetricCard(
                    icon: nil,
                    value: store.snapshot.gear.label,
                    caption: "Gear"
                ) {
                    Task { await store.cycleGear() }
                }

                MetricCard(
                    icon: store.snapshot.headlightOn ? "lightbulb" : "lightbulb_outline",
                    value: store.snapshot.headlightOn ? "On" : "Off",
                    caption: "Headlight",
                    accent: store.snapshot.headlightOn ? Tokens.Colors.green : Tokens.Colors.textFaint
                ) {
                    Task { await store.toggleHeadlight() }
                }
            }
        }
    }
}

/// Which hero element the customize mode is currently editing.
enum HeroElement: Hashable {
    case scooter
    case lock
}


#Preview {
    HomeView()
        .environment(ScooterStore())
}

// MARK: - Faults sheet

struct FaultsSheet: View {
    let faults: [ScooterFault]
    @Environment(ScooterStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AppBackground()

            VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scooter alerts")
                            .font(.system(size: Tokens.Fonts.title, weight: .bold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Error codes reported over Bluetooth")
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.textFaint)
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                        .tint(store.accentColor)
                }
                .padding(.top, Tokens.Space.s12)

                if faults.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: Tokens.Space.s10) {
                            ForEach(faults) { fault in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: Tokens.Space.s12) {
                                        Text(fault.label)
                                            .font(.system(size: Tokens.Fonts.body, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Tokens.Colors.yellow)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Controller fault")
                                                .font(.system(size: Tokens.Fonts.body, weight: .medium))
                                                .foregroundStyle(Tokens.Colors.text)
                                            Text(fault.date.formatted(date: .abbreviated, time: .shortened))
                                                .font(.system(size: Tokens.Fonts.caption))
                                                .foregroundStyle(Tokens.Colors.textFaint)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    Text(fault.summary)
                                        .font(.system(size: Tokens.Fonts.caption))
                                        .foregroundStyle(Tokens.Colors.textDim)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(Tokens.Space.s14)
                                .glassSurface(cornerRadius: Tokens.Radii.chip)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.Space.s20)
        }
    }

    private var emptyState: some View {
        VStack(spacing: Tokens.Space.s10) {
            MaterialIcon(name: "check_circle", size: 40, color: Tokens.Colors.green)
            Text("No alerts")
                .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
            Text("The scooter has not reported any error codes.")
                .font(.system(size: Tokens.Fonts.body))
                .foregroundStyle(Tokens.Colors.textDim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Space.s40)
    }
}

