import SwiftUI

// MARK: - Top bar pieces

struct GlassIconButton: View {
    let icon: String
    var tint: Color = Tokens.Colors.text
    var badge: Int = 0
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                MaterialIcon(name: icon, size: Tokens.Sizes.icon, color: tint)
                    .frame(width: Tokens.Sizes.topButton, height: Tokens.Sizes.topButton)
                    .glassSurface(cornerRadius: Tokens.Sizes.topButton / 2, interactive: true)

                if badge > 0 {
                    Text("\(min(badge, 9))")
                        .font(.system(size: Tokens.Fonts.micro, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(minWidth: 15, minHeight: 15)
                        .background(Circle().fill(Tokens.Colors.red))
                        .overlay(Circle().strokeBorder(Tokens.Colors.bg, lineWidth: 1.5))
                        .offset(x: 2, y: -2)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct NamePill: View {
    let name: String
    var dotColor: Color = Tokens.Colors.accent

    var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            Circle()
                .fill(dotColor)
                .frame(width: 5, height: 5)
                .shadow(color: dotColor.opacity(0.8), radius: 4)
            Text(name)
                .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, Tokens.Space.s10)
        .padding(.vertical, Tokens.Space.s10)
        .glassSurface(cornerRadius: Tokens.Radii.pill)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Scooter: \(name)")
    }
}

struct BluetoothBadge: View {
    let connected: Bool
    var pulsing: Bool = false

    var body: some View {
        ZStack {
            MaterialIcon(
                name: "bluetooth",
                size: 18,
                color: connected || pulsing ? Tokens.Colors.blue : Tokens.Colors.grey
            )

            if !connected && !pulsing {
                Capsule()
                    .fill(Tokens.Colors.grey)
                    .frame(width: 19, height: 1.6)
                    .rotationEffect(.degrees(-45))
            }
        }
        .opacity(pulsing ? 0.55 : 1)
        .animation(
            pulsing ? .easeInOut(duration: 0.65).repeatForever(autoreverses: true) : .default,
            value: pulsing
        )
        .frame(width: Tokens.Sizes.topButton, height: Tokens.Sizes.topButton)
        .glassSurface(cornerRadius: Tokens.Sizes.topButton / 2)
        .accessibilityLabel(connected ? "Bluetooth connected" : (pulsing ? "Pairing" : "Bluetooth disconnected"))
    }
}

struct BatteryBadge: View {
    let percent: Int
    var showPercent: Bool = true
    var connected: Bool = true

    private var color: Color {
        guard connected else { return Tokens.Colors.grey }
        if percent >= 80 { return Tokens.Colors.green }
        if percent >= 20 { return Tokens.Colors.yellow }
        return Tokens.Colors.red
    }

    var body: some View {
        HStack(spacing: 5) {
            if connected && showPercent {
                Text("\(percent)%")
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Colors.text)
            }

            HStack(spacing: 3) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .strokeBorder(color.opacity(0.55), lineWidth: 1.2)

                    GeometryReader { proxy in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(color)
                            .frame(
                                width: connected ? max(2, (proxy.size.width - 4) * CGFloat(max(0, min(100, percent))) / 100) : 0,
                                height: max(1, proxy.size.height - 4)
                            )
                            .padding(2)
                    }

                    if !connected {
                        Capsule()
                            .fill(Tokens.Colors.grey)
                            .frame(width: 24, height: 1.6)
                            .rotationEffect(.degrees(-45))
                    }
                }
                .frame(width: 25, height: 13)

                RoundedRectangle(cornerRadius: 1)
                    .fill(color.opacity(0.55))
                    .frame(width: 2, height: 5)
            }
        }
        .frame(height: Tokens.Sizes.topButton)
        .padding(.horizontal, Tokens.Space.s10)
        .glassSurface(cornerRadius: Tokens.Sizes.topButton / 2)
        .accessibilityLabel(connected ? (showPercent ? "Battery \(percent) percent" : "Battery") : "Battery disconnected")
        .fixedSize()
    }
}

struct RangeLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: Tokens.Fonts.body, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Tokens.Colors.text)
            .padding(.horizontal, Tokens.Space.s12)
            .frame(height: Tokens.Sizes.topButton)
            .glassSurface(cornerRadius: Tokens.Sizes.topButton / 2)
            .accessibilityLabel("\(text) remaining")
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Lock

/// The lock control's outline shape.
enum LockShape: String, CaseIterable, Hashable {
    case circle
    case squircle
    case rounded

    var title: String {
        switch self {
        case .circle: return "Circle"
        case .squircle: return "Squircle"
        case .rounded: return "Rounded"
        }
    }

    var shape: AnyShape {
        switch self {
        case .circle: return AnyShape(Circle())
        case .squircle: return AnyShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        case .rounded: return AnyShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

/// The centrepiece of the dashboard: a glass lock, blue while the scooter is
/// locked and grey once it is open. It floats just right of the scooter's
/// handlebar stem. The outline shape is user-selectable.
struct LockControl: View {
    let isLocked: Bool
    var isBusy: Bool = false
    var shape: LockShape = .circle
    var action: () -> Void

    private var accent: Color { isLocked ? Tokens.Colors.blue : Tokens.Colors.grey }

    var body: some View {
        Button(action: action) {
            ZStack {
                shape.shape
                    .stroke(accent.opacity(isLocked ? 0.28 : 0.10), lineWidth: 1)
                    .frame(width: Tokens.Sizes.lock + 12, height: Tokens.Sizes.lock + 12)

                MaterialIcon(
                    name: isLocked ? "lock" : "lock_open",
                    size: Tokens.Sizes.lockIcon,
                    color: isLocked ? Tokens.Colors.text : Tokens.Colors.textDim
                )
                .frame(width: Tokens.Sizes.lock, height: Tokens.Sizes.lock)
                .background {
                    shape.shape.fill(isLocked ? Tokens.Colors.blue.opacity(0.18) : Tokens.Colors.surface)
                }
                .overlay {
                    shape.shape.stroke(accent.opacity(isLocked ? 0.35 : 0.14), lineWidth: 1)
                }
                .shadow(color: Tokens.Colors.shadow, radius: 14, y: 6)

                if isBusy {
                    ProgressView()
                        .controlSize(.large)
                        .tint(Tokens.Colors.text)
                }
            }
            .frame(width: Tokens.Sizes.lockGesture, height: Tokens.Sizes.lockGesture)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: Tokens.Durations.fast), value: isLocked)
        .accessibilityLabel(isLocked ? "Scooter locked" : "Scooter unlocked")
        .accessibilityHint(isLocked ? "Double tap to unlock" : "Double tap to lock")
    }
}

// MARK: - Metric card

struct MetricCard: View {
    /// Material Icon name; pass `nil` for a text-only tile (the gear tile).
    let icon: String?
    let value: String
    let caption: String
    var accent: Color = Tokens.Colors.textDim
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { card }.buttonStyle(.plain)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let icon {
                MaterialIcon(name: icon, size: 17, color: accent)
                Spacer(minLength: 0)
            }
            Text(value)
                .font(.system(size: icon == nil ? 36 : Tokens.Fonts.metric, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Tokens.Colors.text)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .frame(maxWidth: icon == nil ? .infinity : nil, alignment: icon == nil ? .center : .leading)
                .padding(.top, icon == nil ? 0 : 0)
            Text(caption)
                .font(.system(size: Tokens.Fonts.caption, weight: .medium))
                .foregroundStyle(Tokens.Colors.textFaint)
                .frame(maxWidth: icon == nil ? .infinity : nil, alignment: icon == nil ? .center : .leading)
        }
        .padding(Tokens.Space.s14)
        .frame(maxWidth: .infinity, minHeight: Tokens.Sizes.metric, alignment: icon == nil ? .center : .leading)
        .glassSurface(cornerRadius: Tokens.Radii.metric, interactive: action != nil)
        .contentShape(Rectangle())
    }
}

