import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Live Activity attributes

struct ScooterActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var isLocked: Bool
        var scooterName: String
        var batteryPercent: Int
        var gearLabel: String
    }

    var scooterName: String
}

extension Notification.Name {
    /// Posted by the lock-screen / Dynamic Island buttons when the app is
    /// launched to perform them (AppIntents named by the widget extension).
    static let gogoIntentToggleLock = Notification.Name("gogo.intent.toggleLock")
    static let gogoIntentSetGear = Notification.Name("gogo.intent.setGear")
}

// MARK: - Intents used by the lock screen + Dynamic Island

struct ToggleScooterLockIntent: AppIntent {
    static var title: LocalizedStringResource = "Lock or unlock scooter"
    static var description: IntentDescription = "Toggles the scooter lock over Bluetooth."
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .gogoIntentToggleLock, object: nil)
        return .result()
    }
}

/// Three concrete gear intents (L / M / H) keep the intent parameters simple.
struct SetScooterGearLowIntent: AppIntent {
    static var title: LocalizedStringResource = "Gear low"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .gogoIntentSetGear, object: 1)
        return .result()
    }
}

struct SetScooterGearMediumIntent: AppIntent {
    static var title: LocalizedStringResource = "Gear medium"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .gogoIntentSetGear, object: 2)
        return .result()
    }
}

struct SetScooterGearHighIntent: AppIntent {
    static var title: LocalizedStringResource = "Gear high"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .gogoIntentSetGear, object: 3)
        return .result()
    }
}

// MARK: - Lock screen view

struct ScooterActivityView: View {
    let context: ActivityViewContext<ScooterActivityAttributes>

    private var lockColor: Color {
        context.state.isLocked ? .blue : .gray
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: context.state.isLocked ? "lock.fill" : "lock.open.fill")
                    .foregroundStyle(lockColor)
                Text(context.state.scooterName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Label("\(context.state.batteryPercent)%", systemImage: "battery.75percent")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button(intent: ToggleScooterLockIntent()) {
                    Label(
                        context.state.isLocked ? "Unlock" : "Lock",
                        systemImage: context.state.isLocked ? "lock.open.fill" : "lock.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(lockColor)

                gearButton(intent: SetScooterGearLowIntent(), label: "L")
                gearButton(intent: SetScooterGearMediumIntent(), label: "M")
                gearButton(intent: SetScooterGearHighIntent(), label: "H")
            }
        }
        .padding()
    }

    private func gearButton<I: AppIntent>(intent: I, label: String) -> some View {
        let selected = context.state.gearLabel == label
        return Button(intent: intent) {
            Text(label)
                .font(.caption.weight(.bold))
                .frame(width: 34, height: 30)
        }
        .buttonStyle(.bordered)
        .tint(selected ? .blue : .gray)
    }
}

