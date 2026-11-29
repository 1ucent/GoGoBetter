import SwiftUI
import MapKit
import UIKit
import GogoKit

/// Mount dashboard: rotate to landscape for a CarPlay-style HUD — GPS
/// speedometer on the left, live map on the right. Falls back to the scooter's
/// own speed telemetry when there is no GPS fix.
struct DashboardView: View {
    @Environment(ScooterStore.self) private var store
    @State private var recorder = TripRecorder.shared
    @State private var camera: MapCameraPosition = .automatic
    @State private var refreshTick = 0

    var body: some View {
        GeometryReader { proxy in
            let landscape = proxy.size.width > proxy.size.height
            ZStack {
                AppBackground()

                if landscape {
                    HStack(spacing: 0) {
                        speedPanel
                            .frame(width: proxy.size.width * 0.42)
                            .frame(maxHeight: .infinity)

                        Rectangle()
                            .fill(Tokens.Colors.stroke)
                            .frame(width: 1)

                        mapPanel
                    }
                } else {
                    portraitLayout
                }
            }
        }
        .task { recorder.requestPermission() }
        .onDisappear { recorder.stopUpdating() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            refreshTick += 1
        }
    }

    /// Vertical HUD: big speed, live map and the key stats.
    private var portraitLayout: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: Tokens.Space.s16) {
                speedPanel

                mapPanel
                    .frame(height: 340)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radii.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Tokens.Radii.card, style: .continuous)
                            .strokeBorder(Tokens.Colors.stroke, lineWidth: 1)
                    }

                HStack(spacing: Tokens.Space.s10) {
                    statTile("Battery", "\(store.batteryPercent)%")
                    statTile("Gear", store.snapshot.gear.label)
                    statTile("Range", store.rangeText)
                }
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.top, Tokens.Space.s8)
            .padding(.bottom, Tokens.Space.s24)
        }
    }

    private var mapPanel: some View {
        Map(position: $camera) {
            if recorder.isLocationAuthorized {
                UserAnnotation()
            }
            ForEach(recorder.trips) { trip in
                MapPolyline(coordinates: trip.points.map {
                    CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                })
                .stroke(store.accentColor.opacity(0.6), lineWidth: 2)
            }
        }
        .onAppear { camera = .region(baseRegion) }
    }

    private func statTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textFaint)
            Text(value)
                .font(.system(size: Tokens.Fonts.headline, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Tokens.Colors.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s12)
        .glassSurface(cornerRadius: Tokens.Radii.chip)
    }

    /// Where the map starts: last GPS fix, first trip, or a default city.
    private var baseRegion: MKCoordinateRegion {
        let span = MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        if let location = recorder.lastLocation {
            return MKCoordinateRegion(center: location.coordinate, span: span)
        }
        if let first = recorder.trips.first?.points.first {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: first.latitude, longitude: first.longitude),
                span: span
            )
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
            span: span
        )
    }

    private var rotatePrompt: some View {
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
    }

    /// GPS speed when available, otherwise the scooter's telemetry speed.
    private var speedText: String {
        let kph = recorder.currentSpeedKph > 0 ? recorder.currentSpeedKph : store.snapshot.speedKph
        let value = store.unit == .imperial ? kph * 0.621371 : kph
        return String(format: "%.0f", value)
    }

    private var speedUnitText: String { store.unit == .imperial ? "mph" : "km/h" }
}

#Preview {
    DashboardView().environment(ScooterStore())
}
