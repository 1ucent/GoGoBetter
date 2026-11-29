import SwiftUI
import GogoKit

// MARK: - Shared chrome

/// A settings card matching the rest of the Settings screen.
struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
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
}

struct SettingsRowLabel: View {
    let icon: String
    let title: String
    var accent: Color = Tokens.Colors.blue

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            MaterialIcon(name: icon, size: 17, color: accent)
                .frame(width: 22)
            Text(title)
                .font(.system(size: Tokens.Fonts.body, weight: .medium))
                .foregroundStyle(Tokens.Colors.text)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
