import SwiftUI
import GogoKit

struct RootView: View {
    @State private var store = ScooterStore()
    @State private var tab: AppTab = .home
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()

            if store.needsSafetyNotice {
                SafetyNoticeView()
                    .transition(.opacity)
            } else if store.needsLogin {
                LoginGateView()
                    .transition(.opacity)
            } else {
                TabView(selection: $tab) {
                    HomeView()
                        .tabItem { Label("Home", systemImage: "house.fill") }
                        .tag(AppTab.home)

                    DashboardView()
                        .tabItem { Label("Dashboard", systemImage: "gauge.with.dots.needle.67percent") }
                        .tag(AppTab.dashboard)

                    TripsView()
                        .tabItem { Label("Trips", systemImage: "map.fill") }
                        .tag(AppTab.trips)

                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                        .tag(AppTab.settings)

                    ProfileView()
                        .tabItem { Label("Profile", systemImage: "person.fill") }
                        .tag(AppTab.profile)
                }
                .toolbarBackground(.hidden, for: .tabBar)

                if store.isDemoMode {
                    demoBanner
                }

                if let toast = store.toast {
                    Text(toast)
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.text)
                        .padding(.horizontal, Tokens.Space.s16)
                        .padding(.vertical, Tokens.Space.s10)
                        .glassSurface(cornerRadius: Tokens.Radii.pill)
                        .padding(.bottom, 64)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
        }
        .environment(store)
        .tint(store.accentColor)
        .preferredColorScheme(store.preferredColorScheme)
        .task { await store.start() }
        .task { await AIAdvisor.shared.refreshIfNeeded() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await AIAdvisor.shared.refreshIfNeeded() }
        }
        .animation(.easeInOut(duration: 0.22), value: store.needsSafetyNotice)
        .animation(.easeInOut(duration: 0.22), value: store.needsLogin)
        .animation(.snappy(duration: 0.25), value: store.toast)
        .alert(
            "Scooter",
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { store.lastError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
    }

    /// Floating banner shown while a simulated scooter is attached.
    private var demoBanner: some View {
        VStack {
            HStack(spacing: 8) {
                MaterialIcon(name: "smart_toy", size: 15, color: store.accentColor)
                Text("Demo mode")
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.text)
                Spacer()
                Button("Exit") { store.exitDemo() }
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .tint(store.accentColor)
            }
            .padding(.horizontal, Tokens.Space.s14)
            .padding(.vertical, Tokens.Space.s8)
            .glassSurface(cornerRadius: Tokens.Radii.pill)
            .padding(.horizontal, Tokens.Space.s40)
            Spacer()
        }
        .padding(.top, Tokens.Space.s6)
        .allowsHitTesting(true)
    }
}

#Preview {
    RootView()
}
