import SwiftUI
import GogoKit

extension Color {
    /// `0xRRGGBBAA`, matching the hex strings in `design/tokens.json`.
    init(rgba: UInt32) {
        self.init(
            .sRGB,
            red: Double((rgba >> 24) & 0xFF) / 255,
            green: Double((rgba >> 16) & 0xFF) / 255,
            blue: Double((rgba >> 8) & 0xFF) / 255,
            opacity: Double(rgba & 0xFF) / 255
        )
    }

    init(hex: String) {
        var value: UInt32 = 0
        let cleaned = hex.replacingOccurrences(of: "#", with: "")
        Scanner(string: cleaned).scanHexInt32(&value)
        if cleaned.count == 6 { value = (value << 8) | 0xFF }
        self.init(rgba: value)
    }
}

extension UnitSystem {
    /// Distance for display, e.g. `18.4 mi`.
    func formattedDistance(kilometers: Double, fractionDigits: Int = 0) -> String {
        let value = distance(fromKilometers: kilometers)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        let number = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.0f", value)
        return "\(number) \(distanceSuffix)"
    }

    /// Ride time in hours, e.g. `37.4 h`.
    func formattedRideTime(seconds: Int) -> String {
        let hours = Double(seconds) / 3600
        return String(format: hours >= 100 ? "%.0f h" : "%.1f h", hours)
    }
}
