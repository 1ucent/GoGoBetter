import SwiftUI
import GogoKit

struct RootView: View {
    @State private var store = ScooterStore()
    @State private var tab: AppTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()

            if store.needsLogin {
                LoginGateView()
                    .transition(.opacity)
            } else {
                content
                GlassTabBar(selection: $tab, store: store)

                if let toast = store.toast {
                    Text(toast)
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.text)
                        .padding(.horizontal, Tokens.Space.s16)
                        .padding(.vertical, Tokens.Space.s10)
                        .glassSurface(cornerRadius: Tokens.Radii.pill)
                        .padding(.bottom, Tokens.Sizes.tabbar + Tokens.Space.s24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
        }
        .environment(store)
        .tint(store.accentColor)
        .task { await store.start() }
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

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .home:
            HomeView()
        case .settings:
            SettingsView()
        case .profile:
            ProfileView()
        }
    }
}

#Preview {
    RootView()
}
