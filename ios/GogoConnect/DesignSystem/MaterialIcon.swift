import SwiftUI
import UIKit

/// Renders a Google **Material Icon** using the bundled ligature font
/// (`MaterialIcons-Regular.ttf`, registered via `UIAppFonts`).
///
/// Falls back to the nearest SF Symbol if the font is missing, so the UI never
/// shows tofu boxes.
struct MaterialIcon: View {
    let name: String
    var size: CGFloat = Tokens.Sizes.icon
    var color: Color = Tokens.Colors.text

    private static let family = "Material Icons"
    private static let postScriptName = "MaterialIcons-Regular"

    /// True when the bundled font is actually available to CoreText.
    static let isAvailable: Bool = {
        UIFont(name: family, size: 12) != nil || UIFont(name: postScriptName, size: 12) != nil
    }()

    var body: some View {
        Group {
            if Self.isAvailable {
                Text(name)
                    .font(.custom(Self.isAvailable ? family : postScriptName, size: size))
            } else {
                Image(systemName: Self.fallbackSymbol(for: name))
                    .font(.system(size: size * 0.92, weight: .semibold))
            }
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .fixedSize()
        .accessibilityHidden(true)
    }

    private static func fallbackSymbol(for name: String) -> String {
        switch name {
        case "home": return "house.fill"
        case "settings": return "gearshape.fill"
        case "notifications": return "bell.fill"
        case "bluetooth": return "bolt.horizontal"
        case "lock": return "lock.fill"
        case "lock_open": return "lock.open.fill"
        case "schedule": return "clock"
        case "speed": return "speedometer"
        case "lightbulb": return "lightbulb.fill"
        case "lightbulb_outline": return "lightbulb"
        case "label": return "tag.fill"
        case "image": return "photo.fill"
        case "photo_camera": return "camera.fill"
        case "bolt": return "bolt.fill"
        case "autorenew": return "arrow.triangle.2.circlepath"
        case "straighten": return "ruler.fill"
        case "chevron_right": return "chevron.right"
        case "refresh": return "arrow.clockwise"
        case "person": return "person.fill"
        case "check_circle": return "checkmark.seal.fill"
        case "email": return "envelope.fill"
        case "error": return "exclamationmark.triangle.fill"
        default: return "circle"
        }
    }
}

#Preview {
    HStack(spacing: 18) {
        ForEach(["home", "lock", "lock_open", "settings", "speed", "lightbulb"], id: \.self) { name in
            MaterialIcon(name: name, size: 28)
        }
    }
    .padding()
    .background(Tokens.Colors.bg)
}
