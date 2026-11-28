import SwiftUI
import UIKit

/// AMOLED canvas with an optional user-chosen background image, cropped to fill
/// and dimmed so the dashboard stays readable.
struct AppBackground: View {
    @Environment(ScooterStore.self) private var store: ScooterStore?

    var body: some View {
        ZStack(alignment: .top) {
            Color.black

            if let store, let data = store.backgroundImageData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipped()
                    .overlay(Color.black.opacity(0.86))
                    .allowsHitTesting(false)
            }

            LinearGradient(
                colors: [Tokens.Colors.surface, .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 180)
        }
        .ignoresSafeArea()
    }
}

/// Liquid Glass surface with a hand-rolled fallback for older SDKs.
///
/// On iOS 26+ this calls the real Liquid Glass API (`.glassEffect(_:in:)`),
/// including the interactive variant for tappable surfaces.
struct GlassSurface: ViewModifier {
    var tint: Color?
    var cornerRadius: CGFloat = Tokens.Radii.card
    var interactive: Bool = false
    var strokeOpacity: Double = 1

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    /// Material approximation used below iOS 26 or when building with an older SDK.
    private func fallback(_ content: Content) -> some View {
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
            .shadow(color: Tokens.Colors.shadow, radius: 10, y: 4)
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var glass: Glass {
        let base = Glass.regular.tint(tint)
        return interactive ? base.interactive() : base
    }
    #endif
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

/// Hairline rule used to separate the dash from the metric grid.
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

