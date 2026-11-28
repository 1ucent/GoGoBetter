// GENERATED FILE - do not edit.
// Source: design/tokens.json via design/gen-tokens.ps1
import SwiftUI
import UIKit

enum Tokens {
    enum Colors {
        /// A color that follows the system appearance (light / dark mode).
        private static func theme(light: UInt32, dark: UInt32) -> Color {
            Color(uiColor: UIColor { trait in
                let rgba = trait.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((rgba >> 24) & 0xFF) / 255,
                    green: CGFloat((rgba >> 16) & 0xFF) / 255,
                    blue: CGFloat((rgba >> 8) & 0xFF) / 255,
                    alpha: CGFloat(rgba & 0xFF) / 255
                )
            })
        }

        static let bg = theme(light: 0xF3F4F7FF, dark: 0x000000FF)
        static let bgDeep = theme(light: 0xF3F4F7FF, dark: 0x000000FF)
        static let surface = theme(light: 0xFFFFFF8C, dark: 0xFFFFFF0A)
        static let surfaceStrong = theme(light: 0xFFFFFFB3, dark: 0xFFFFFF14)
        static let stroke = theme(light: 0x0000001F, dark: 0xFFFFFF1F)
        static let strokeSoft = theme(light: 0x00000012, dark: 0xFFFFFF0F)
        static let text = theme(light: 0x15171CFF, dark: 0xFFFFFFFF)
        static let textDim = theme(light: 0x4E5159FF, dark: 0x9A9AA2FF)
        static let textFaint = theme(light: 0x767B85FF, dark: 0x6C6C74FF)
        static let accent = Color(rgba: 0x4C8DFFFF)
        static let accentSoft = Color(rgba: 0x8FB6FFFF)
        static let blue = Color(rgba: 0x4C8DFFFF)
        static let blueDeep = Color(rgba: 0x0B1A33FF)
        static let green = Color(rgba: 0x3CCB7FFF)
        static let yellow = Color(rgba: 0xE0B155FF)
        static let red = Color(rgba: 0xE9606BFF)
        static let grey = Color(rgba: 0x5E5E66FF)
        static let shadow = theme(light: 0x0000002E, dark: 0x000000CC)
    }
    enum Radii {
        static let pill: CGFloat = 999
        static let card: CGFloat = 24
        static let large: CGFloat = 32
        static let chip: CGFloat = 16
        static let metric: CGFloat = 22
    }
    enum Space {
        static let s2: CGFloat = 2
        static let s4: CGFloat = 4
        static let s6: CGFloat = 6
        static let s8: CGFloat = 8
        static let s10: CGFloat = 10
        static let s12: CGFloat = 12
        static let s14: CGFloat = 14
        static let s16: CGFloat = 16
        static let s18: CGFloat = 18
        static let s20: CGFloat = 20
        static let s24: CGFloat = 24
        static let s28: CGFloat = 28
        static let s32: CGFloat = 32
        static let s40: CGFloat = 40
        static let s56: CGFloat = 56
    }
    enum Fonts {
        static let display: CGFloat = 54
        static let title: CGFloat = 22
        static let headline: CGFloat = 17
        static let body: CGFloat = 15
        static let caption: CGFloat = 12
        static let micro: CGFloat = 11
        static let metric: CGFloat = 26
        static let lock: CGFloat = 13
    }
    enum Sizes {
        static let hero: CGFloat = 236
        static let lock: CGFloat = 134
        static let lockGesture: CGFloat = 146
        static let lockIcon: CGFloat = 56
        static let tabbar: CGFloat = 64
        static let icon: CGFloat = 18
        static let topButton: CGFloat = 38
        static let metric: CGFloat = 112
    }
    enum Durations {
        static let fast: Double = 0.18
        static let standard: Double = 0.28
        static let slow: Double = 0.45
    }
}
