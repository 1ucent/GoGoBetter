import WidgetKit
import SwiftUI
import ActivityKit

@main
struct GogoConnectWidgetBundle: WidgetBundle {
    var body: some Widget {
        ScooterLiveActivityWidget()
    }
}

/// Lock Screen + Dynamic Island controls for the connected scooter.
struct ScooterLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ScooterActivityAttributes.self) { context in
            ScooterActivityView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(
                        context.state.isLocked ? "Locked" : "Open",
                        systemImage: context.state.isLocked ? "lock.fill" : "lock.open.fill"
                    )
                    .font(.caption2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(context.state.batteryPercent)%")
                        .font(.caption2.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        Button(intent: ToggleScooterLockIntent()) {
                            Label(
                                context.state.isLocked ? "Unlock" : "Lock",
                                systemImage: context.state.isLocked ? "lock.open.fill" : "lock.fill"
                            )
                            .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)

                        Button(intent: SetScooterGearLowIntent()) {
                            Text("L").font(.caption2.weight(.bold))
                        }
                        .buttonStyle(.bordered)

                        Button(intent: SetScooterGearMediumIntent()) {
                            Text("M").font(.caption2.weight(.bold))
                        }
                        .buttonStyle(.bordered)

                        Button(intent: SetScooterGearHighIntent()) {
                            Text("H").font(.caption2.weight(.bold))
                        }
                        .buttonStyle(.bordered)
                    }
                    .tint(.blue)
                }
            } compactLeading: {
                Image(systemName: context.state.isLocked ? "lock.fill" : "lock.open.fill")
            } compactTrailing: {
                Text(context.state.gearLabel)
                    .font(.caption2.weight(.bold))
            } minimal: {
                Image(systemName: context.state.isLocked ? "lock.fill" : "lock.open.fill")
            }
        }
    }
}
