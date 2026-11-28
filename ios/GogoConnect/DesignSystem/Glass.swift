import SwiftUI

/// Deep night gradient with two soft brand blooms, behind every screen.
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Tokens.Colors.bg, Tokens.Colors.bgDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Tokens.Colors.accent.opacity(0.20), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 460
            )
            RadialGradient(
                colors: [Tokens.Colors.blue.opacity(0.18), .clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}

/// Liquid Glass surface with a hand-rolled fallback for older SDKs.
///
/// On iOS 26+ this calls the real Liquid Glass API
/// (`.glassEffect(_:in:)`), including the interactive variant for tappable
/// surfaces. Everything below iOS 26 gets the closest material approximation so
/// the layout and spacing stay identical.
struct GlassSurface: ViewModifier {
    var tint: Color?
    var cornerRadius: CGFloat = Tokens.Radii.card
    var interactive: Bool = false
    var strokeOpacity: Double = 1

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(Tokens.Colors.surface)
                        if let tint { shape.fill(tint) }
                    }
                }
                .overlay {
                    shape.strokeBorder(Tokens.Colors.stroke.opacity(strokeOpacity), lineWidth: 1)
                }
                .clipShape(shape)
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        let base = Glass.regular.tint(tint)
        return interactive ? base.interactive() : base
    }
}

extension View {
    func glassSurface(
        tint: Color? = nil,
        cornerRadius: CGFloat = Tokens.Radii.card,
        interactive: Bool = false
    ) -> some View {
        modifier(GlassSurface(tint: tint, cornerRadius: cornerRadius, interactive: interactive))
    }
}

/// Thin gradient rule used to separate the dash from the metric grid.
struct GradientDivider: View {
    var body: some View {
        LinearGradient(
            colors: [.clear, Tokens.Colors.stroke, .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 1)
        .padding(.vertical, Tokens.Space.s18)
    }
}

/// Soft glow used behind the lock control and the scooter hero.
struct BrandGlow: View {
    var color: Color = Tokens.Colors.accent
    var radius: CGFloat = 160
    var opacity: Double = 0.35

    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color.opacity(opacity), .clear],
                    center: .center,
                    startRadius: 4,
                    endRadius: radius
                )
            )
            .frame(width: radius * 2, height: radius * 2)
            .blur(radius: 24)
            .allowsHitTesting(false)
    }
}
