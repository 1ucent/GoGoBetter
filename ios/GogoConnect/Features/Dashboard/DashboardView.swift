import SwiftUI
import MapKit
import GogoKit

/// Mount dashboard: rotate to landscape for a CarPlay-style HUD — GPS
/// speedometer on the left, live map on the right.
struct DashboardView: View {
    @Environment(ScooterStore.self) private var store
    @State private var recorder = TripRecorder.shared

    var body: some View {
        GeometryReader { proxy in
            let landscape = proxy.size.width > proxy.size.height
            ZStack {
                AppBackground()

                if landscape {
                    HStack(spacing: 0) {
                        speedPanel
                            .frame(width: proxy.size.width * 0.42)

                        Rectangle()
                            .fill(Tokens.Colors.stroke)
                            .frame(width: 1)

                        Map(initialPosition: .userLocation(fallback: .automatic)) {
                            UserAnnotation()
                            ForEach(recorder.trips) { trip in
                                MapPolyline(coordinates: trip.points.map {
                                    CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                                })
                                .stroke(store.accentColor.opacity(0.6), lineWidth: 2)
                            }
                        }
                    }
                } else {
                    VStack(spacing: Tokens.Space.s12) {
                        MaterialIcon(name: "screen_rotation", size: 44, color: Tokens.Colors.textFaint)
                        Text("Rotate your phone")
                            .font(.system(size: Tokens.Fonts.title, weight: .bold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Landscape turns this tab into a mount dashboard — GPS speed on the left, map on the right.")
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Tokens.Space.s40)
                    }
                }
            }
        }
        .task { recorder.requestPermission() }
        .onDisappear { recorder.stopUpdating() }
    }

    private var speedPanel: some View {
        VStack(spacing: Tokens.Space.s16) {
            Text(store.snapshot.name)
                .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textDim)
                .lineLimit(1)

            Text(speedText)
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(store.accentColor)
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            Text(speedUnitText)
                .font(.system(size: Tokens.Fonts.headline, weight: .medium))
                .foregroundStyle(Tokens.Colors.textDim)

            HStack(spacing: Tokens.Space.s14) {
                Label("\(store.batteryPercent)%", systemImage: "battery.75percent")
                Label(store.snapshot.gear.label, systemImage: "gauge.with.dots.needle.50percent")
            }
            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
            .foregroundStyle(Tokens.Colors.text)
            .padding(.horizontal, Tokens.Space.s14)
            .padding(.vertical, Tokens.Space.s10)
            .glassSurface(cornerRadius: Tokens.Radii.pill)
        }
        .frame(maxHeight: .infinity)
    }

    private var speedText: String {
        let kph = recorder.currentSpeedKph
        let value = store.unit == .imperial ? kph * 0.621371 : kph
        return String(format: "%.0f", value)
    }

    private var speedUnitText: String { store.unit == .imperial ? "mph" : "km/h" }
}

#Preview {
    DashboardView().environment(ScooterStore())
}
