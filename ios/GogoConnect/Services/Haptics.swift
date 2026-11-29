import UIKit

/// One place for every haptic in the app so feedback feels consistent.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notifier = UINotificationFeedbackGenerator()

    static func tap() {
        light.impactOccurred()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        switch style {
        case .light, .soft:
            light.impactOccurred()
        case .heavy, .rigid:
            heavy.impactOccurred()
        default:
            medium.impactOccurred()
        }
    }

    static func select() {
        selectionGenerator.selectionChanged()
    }

    static func success() {
        notifier.notificationOccurred(.success)
    }

    static func warning() {
        notifier.notificationOccurred(.warning)
    }

    static func error() {
        notifier.notificationOccurred(.error)
    }

    /// Warms the generators so the first haptic is not delayed.
    static func prepare() {
        light.prepare()
        medium.prepare()
        heavy.prepare()
        selectionGenerator.prepare()
        notifier.prepare()
    }
}
