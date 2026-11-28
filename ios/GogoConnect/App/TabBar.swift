import SwiftUI
import UIKit
import GogoKit

enum AppTab: String, CaseIterable, Identifiable {
    case settings
    case home
    case dashboard
    case trips
    case profile

    var id: String { rawValue }

    var label: String {
        switch self {
        case .settings: return "Settings"
        case .home: return "Home"
        case .dashboard: return "Dashboard"
        case .trips: return "Trips"
        case .profile: return "Profile"
        }
    }

    var icon: String {
        switch self {
        case .settings: return "settings"
        case .home: return "home"
        case .dashboard: return "speed"
        case .trips: return "map"
        case .profile: return "person"
        }
    }
}

/// Wraps children in a `GlassEffectContainer` on iOS 26 so Liquid Glass shapes
/// merge while animating; harmless passthrough on older systems.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = Tokens.Space.s14
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct GlassTabBar: View {
    @Binding var selection: AppTab
    let store: ScooterStore

    var body: some View {
        GlassGroup(spacing: Tokens.Space.s12) {
            HStack(spacing: Tokens.Space.s6) {
                tabButton(.settings)
                tabButton(.home)
                profileButton
            }
            .padding(Tokens.Space.s8)
            .glassSurface(cornerRadius: Tokens.Radii.pill)
        }
        .padding(.horizontal, Tokens.Space.s28)
        .padding(.bottom, Tokens.Space.s8)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let selected = selection == tab
        return Button {
            withAnimation(.snappy(duration: Tokens.Durations.fast)) { selection = tab }
        } label: {
            HStack(spacing: Tokens.Space.s6) {
                MaterialIcon(
                    name: tab.icon,
                    size: 20,
                    color: selected ? store.accentColor : Tokens.Colors.textDim
                )
                if selected {
                    Text(tab.label)
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .foregroundStyle(selected ? store.accentColor : Tokens.Colors.textDim)
            .padding(.horizontal, selected ? Tokens.Space.s14 : Tokens.Space.s12)
            .frame(height: 44)
            .background {
                if selected {
                    Capsule()
                        .fill(store.accentColor.opacity(0.14))
                        .overlay {
                            Capsule().strokeBorder(store.accentColor.opacity(0.35), lineWidth: 1)
                        }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var profileButton: some View {
        let selected = selection == .profile
        return Button {
            withAnimation(.snappy(duration: Tokens.Durations.fast)) { selection = .profile }
        } label: {
            avatar
                .frame(width: 34, height: 34)
                .clipShape(Circle())
                .overlay {
                    Circle().strokeBorder(
                        selected ? store.accentColor : Tokens.Colors.stroke,
                        lineWidth: selected ? 1.6 : 1
                    )
                }
                .shadow(color: selected ? store.accentColor.opacity(0.45) : .clear, radius: 10)
                .padding(.horizontal, Tokens.Space.s6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Profile")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var avatar: some View {
        if let image = store.profileImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Circle().fill(Tokens.Colors.surfaceStrong)
                MaterialIcon(name: "person", size: 16, color: Tokens.Colors.textDim)
            }
        }
    }
}

#Preview {
    ZStack {
        AppBackground()
        GlassTabBar(selection: .constant(.home), store: ScooterStore())
    }
}
