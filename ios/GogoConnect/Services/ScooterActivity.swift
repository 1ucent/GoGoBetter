import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import GogoKit

// MARK: - Live Activity attributes

struct ScooterActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var isLocked: Bool
        var scooterName: String
    }

    var scooterName: String
}

// MARK: - Bridge so the AppIntent can reach the live store

@MainActor
final class ScooterActivityBridge {
    static let shared = ScooterActivityBridge()
    weak var store: ScooterStore?

    func toggleLock() async {
        await store?.toggleLock()
    }
}

// MARK: - Lock / unlock intent for the Lock Screen + Dynamic Island

struct ToggleScooterLockIntent: AppIntent {
    static var title: LocalizedStringResource = "Lock or unlock scooter"
    static var description: IntentDescription = "Toggles the scooter lock over Bluetooth."
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        await ScooterActivityBridge.shared.toggleLock()
        return .result()
    }
}

// MARK: - Live Activity view

struct ScooterActivityView: View {
    let context: ActivityViewContext<ScooterActivityAttributes>

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.scooterName)
                    .font(.headline)
                Text(context.state.isLocked ? "Locked" : "Unlocked")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(intent: ToggleScooterLockIntent()) {
                Image(systemName: context.state.isLocked ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: 18, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(context.state.isLocked ? .blue : .gray)
        }
        .padding()
    }
}
