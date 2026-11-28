import Foundation
import CoreLocation
import Observation

struct TripPoint: Codable, Hashable, Sendable {
    var latitude: Double
    var longitude: Double
    var altitudeMeters: Double
    var speedMps: Double
    var timestamp: Date
}

struct ScooterTrip: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var start: Date
    var end: Date
    var points: [TripPoint]

    var distanceMeters: Double {
        var total = 0.0
        var previous: TripPoint?
        for point in points {
            defer { previous = point }
            guard let previous else { continue }
            total += Self.haversine(from: previous, to: point)
        }
        return total
    }

    var durationSeconds: TimeInterval { max(1, end.timeIntervalSince(start)) }

    var averageSpeedMps: Double { distanceMeters / durationSeconds }

    /// Cumulative climb: the sum of every positive altitude step.
    var elevationGainMeters: Double {
        var gain = 0.0
        var previous: TripPoint?
        for point in points {
            defer { previous = point }
            if let previous { gain += max(0, point.altitudeMeters - previous.altitudeMeters) }
        }
        return gain
    }

    private static func haversine(from a: TripPoint, to b: TripPoint) -> Double {
        let radius = 6_371_000.0
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(h)))
    }
}

/// Records ride paths with CoreLocation. A trip starts when the scooter moves
/// (telemetry speed > 2 km/h) and finishes after 10 s of stillness. Also feeds
/// the GPS speedometer and the hill-aware range estimate.
@MainActor
@Observable
final class TripRecorder: NSObject {
    static let shared = TripRecorder()

    private(set) var isRecording = false
    private(set) var currentSpeedKph: Double = 0
    private(set) var currentTripElevationGainMeters: Double = 0
    private(set) var trips: [ScooterTrip] = []

    /// Most recent GPS fix, used by the dashboard map and the ride planner.
    private(set) var lastLocation: CLLocation?

    /// Whether the app may use the user's location (for `UserAnnotation`).
    var isLocationAuthorized: Bool {
        let status = manager.authorizationStatus
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    private let manager = CLLocationManager()
    private var points: [TripPoint] = []
    private var lastMovingAt = Date.distantPast
    private let tripsURL: URL = {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("trips.json")
    }()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .fitness
        manager.distanceFilter = 3
        loadTrips()
    }

    func requestPermission() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func stopUpdating() {
        manager.stopUpdatingLocation()
    }

    /// Called with every telemetry speed sample. Starts a trip when moving and
    /// finishes it after ten seconds of stillness.
    func noteSpeed(_ kph: Double) {
        if kph > 2 {
            lastMovingAt = Date()
            if !isRecording { startTrip() }
        } else if isRecording, Date().timeIntervalSince(lastMovingAt) > 10 {
            stopTrip()
        }
    }

    private func startTrip() {
        isRecording = true
        points = []
        currentTripElevationGainMeters = 0
        manager.startUpdatingLocation()
    }

    private func stopTrip() {
        guard isRecording else { return }
        isRecording = false
        manager.stopUpdatingLocation()
        if points.count >= 2, let first = points.first, let last = points.last {
            trips.insert(
                ScooterTrip(id: UUID(), start: first.timestamp, end: last.timestamp, points: points),
                at: 0
            )
            saveTrips()
        }
        points = []
        currentTripElevationGainMeters = 0
    }

    private func loadTrips() {
        guard let data = try? Data(contentsOf: tripsURL) else { return }
        trips = (try? JSONDecoder().decode([ScooterTrip].self, from: data)) ?? []
    }

    private func saveTrips() {
        if let data = try? JSONEncoder().encode(trips) {
            try? data.write(to: tripsURL, options: .atomic)
        }
    }
}

// The location manager is created on the main thread, so every delegate
// callback already runs on the main actor.
extension TripRecorder: @preconcurrency CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        lastLocation = location
        currentSpeedKph = max(0, location.speed * 3.6)
        guard isRecording else { return }

        let point = TripPoint(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            altitudeMeters: location.altitude,
            speedMps: max(0, location.speed),
            timestamp: location.timestamp
        )
        if let last = points.last {
            currentTripElevationGainMeters += max(0, point.altitudeMeters - last.altitudeMeters)
        }
        points.append(point)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
}
