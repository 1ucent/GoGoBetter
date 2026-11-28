import SwiftUI
import GogoKit

struct HomeView: View {
    @Environment(ScooterStore.self) private var store
    @State private var showFaults = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                topBar
                hero
                GradientDivider()
                metrics
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.top, Tokens.Space.s8)
            .padding(.bottom, Tokens.Space.s56 + Tokens.Space.s56)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(AppBackground())
        .sensoryFeedback(.impact(weight: .medium), trigger: store.isLocked)
        .sensoryFeedback(.selection, trigger: store.snapshot.gear)
        .sheet(isPresented: $showFaults) {
            FaultsSheet(faults: store.faults)
                .presentationDetents([.medium, .large])
                .presentationBackground(.clear)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: Tokens.Space.s8) {
            GlassIconButton(
                icon: "notifications",
                tint: store.faults.isEmpty ? Tokens.Colors.text : Tokens.Colors.yellow,
                badge: store.faults.count
            ) {
                showFaults = true
            }

            NamePill(name: store.snapshot.name)
                .frame(maxWidth: 128, alignment: .leading)
                .layoutPriority(1)

            Spacer(minLength: Tokens.Space.s4)

            BluetoothBadge(connected: store.isConnected)
            BatteryBadge(percent: store.batteryPercent)
            RangeLabel(text: store.rangeText)
        }
    }

    // MARK: Hero

    private var hero: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let custom = store.heroImage {
                        Image(uiImage: custom)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image("scooter-hero")
                            .resizable()
                            .scaledToFit()
                    }
                }
                .frame(maxWidth: .infinity)
                .shadow(color: Tokens.Colors.shadow, radius: 26, y: 18)
                .accessibilityHidden(true)

                // Just right of the scooter's stem (stem spans ~29-40% of the artwork).
                LockControl(isLocked: store.isLocked, isBusy: store.isBusy) {
                    Task { await store.toggleLock() }
                }
                .position(x: proxy.size.width * 0.62, y: proxy.size.height * 0.50)
            }
        }
        .frame(height: 320)
        .padding(.top, Tokens.Space.s4)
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

#Preview {
    HomeView()
        .environment(ScooterStore())
}

// MARK: - Faults sheet

struct FaultsSheet: View {
    let faults: [ScooterFault]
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
                        .tint(Tokens.Colors.accent)
                }
                .padding(.top, Tokens.Space.s12)

                if faults.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: Tokens.Space.s10) {
                            ForEach(faults) { fault in
                                HStack(spacing: Tokens.Space.s12) {
                                    Text("E\(fault.code)")
                                        .font(.system(size: Tokens.Fonts.body, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Tokens.Colors.yellow)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Reported by the controller")
                                            .font(.system(size: Tokens.Fonts.body, weight: .medium))
                                            .foregroundStyle(Tokens.Colors.text)
                                        Text(fault.date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.system(size: Tokens.Fonts.caption))
                                            .foregroundStyle(Tokens.Colors.textFaint)
                                    }
                                    Spacer(minLength: 0)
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

