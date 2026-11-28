import SwiftUI
import MapKit
import GogoKit

/// Map tab: recorded ride paths with per-trip details (distance, time, average
/// speed, climb).
struct TripsView: View {
    @Environment(ScooterStore.self) private var store
    @State private var recorder = TripRecorder.shared

    var body: some View {
        VStack(spacing: Tokens.Space.s12) {
            header

            Map(initialPosition: .region(region)) {
                ForEach(recorder.trips) { trip in
                    MapPolyline(coordinates: trip.points.map {
                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                    })
                    .stroke(store.accentColor, lineWidth: 3)
                }
                UserAnnotation()
            }
            .frame(maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radii.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Tokens.Radii.card, style: .continuous)
                    .strokeBorder(Tokens.Colors.stroke, lineWidth: 1)
            }

            tripList
        }
        .padding(.horizontal, Tokens.Space.s20)
        .padding(.top, Tokens.Space.s12)
        .padding(.bottom, Tokens.Space.s24)
        .background(AppBackground())
        .task { recorder.requestPermission() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Trips")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Tokens.Colors.text)
            Spacer()
            if recorder.isRecording {
                HStack(spacing: Tokens.Space.s8) {
                    Circle().fill(Tokens.Colors.red).frame(width: 7, height: 7)
                    Text("Recording")
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.textDim)
                }
                .padding(.horizontal, Tokens.Space.s12)
                .padding(.vertical, Tokens.Space.s8)
                .glassSurface(cornerRadius: Tokens.Radii.pill)
            }
        }
    }

    private var region: MKCoordinateRegion {
        guard let first = recorder.trips.first?.points.first else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            )
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: first.latitude, longitude: first.longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        )
    }

    private var tripList: some View {
        ScrollView {
            VStack(spacing: Tokens.Space.s10) {
                ForEach(recorder.trips) { trip in
                    tripRow(trip)
                }
                if recorder.trips.isEmpty {
                    VStack(spacing: Tokens.Space.s8) {
                        MaterialIcon(name: "route", size: 30, color: Tokens.Colors.textFaint)
                        Text("No trips yet")
                            .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                            .foregroundStyle(Tokens.Colors.text)
                        Text("Ride with the app open to record your path, distance and climb.")
                            .font(.system(size: Tokens.Fonts.caption))
                            .foregroundStyle(Tokens.Colors.textDim)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, Tokens.Space.s24)
                }
            }
        }
        .frame(maxHeight: 220)
    }

    private func tripRow(_ trip: ScooterTrip) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(trip.start.formatted(date: .abbreviated, time: .shortened))
                .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textFaint)
            HStack(spacing: Tokens.Space.s16) {
                stat("Distance", store.unit.formattedDistance(kilometers: trip.distanceMeters / 1000))
                stat("Time", timeText(trip.durationSeconds))
                stat("Avg", averageText(trip.averageSpeedMps))
                stat("Climb", String(format: "%.0f m", trip.elevationGainMeters))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s14)
        .glassSurface(cornerRadius: Tokens.Radii.chip)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textFaint)
            Text(value)
                .font(.system(size: Tokens.Fonts.body, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
                .lineLimit(1)
        }
    }

    private func timeText(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, secs)
    }

    private func averageText(_ mps: Double) -> String {
        let kph = mps * 3.6
        return store.unit == .imperial
            ? String(format: "%.1f mph", kph * 0.621371)
            : String(format: "%.1f km/h", kph)
    }
}

#Preview {
    TripsView().environment(ScooterStore())
}
