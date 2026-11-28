import SwiftUI

/// User-selectable accent colors, persisted by name in `ScooterStore`.
enum AccentPalette {
    static let options = ["blue", "green", "orange", "purple", "pink"]

    static func color(named name: String) -> Color {
        switch name {
        case "green": return Color(rgba: 0x3CCB7FFF)
        case "orange": return Color(rgba: 0xFF9F45FF)
        case "purple": return Color(rgba: 0xB07CFFFF)
        case "pink": return Color(rgba: 0xFF6FA5FF)
        default: return Tokens.Colors.accent
        }
    }
}
