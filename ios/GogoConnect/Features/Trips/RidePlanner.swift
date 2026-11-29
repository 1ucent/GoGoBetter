import Foundation
import CoreLocation
import MapKit
import Observation

/// Plans a ride to a chosen destination: computes a scooter-friendly route
/// (walking directions avoid highways), samples its elevation profile, and
/// returns the numbers the range check needs.
@MainActor
@Observable
final class RidePlanner: NSObject, MKLocalSearchCompleterDelegate {
    enum State: Equatable {
        case idle
        case loading
        case ready(RidePlan)
        case failed(String)
    }

    struct RidePlan: Equatable {
        var destination: CLLocationCoordinate2D
        var origin: CLLocationCoordinate2D
        var routeDistanceMeters: Double
        var straightLineMeters: Double
        var ascentMeters: Double
        var descentMeters: Double
        var points: [CLLocationCoordinate2D]
        var sampledElevations: [Double]
        var walkZones: [WalkZone]

        static func == (lhs: RidePlan, rhs: RidePlan) -> Bool {
            lhs.destination.latitude == rhs.destination.latitude
                && lhs.destination.longitude == rhs.destination.longitude
                && lhs.origin.latitude == rhs.origin.latitude
                && lhs.origin.longitude == rhs.origin.longitude
                && lhs.routeDistanceMeters == rhs.routeDistanceMeters
                && lhs.ascentMeters == rhs.ascentMeters
                && lhs.descentMeters == rhs.descentMeters
        }
    }

    /// A stretch steeper than the A10's 15° stalling point.
    struct WalkZone: Equatable, Identifiable {
        var id = UUID()
        var start: CLLocationCoordinate2D
        var end: CLLocationCoordinate2D
        var gradePercent: Double
        var lengthMeters: Double

        static func == (lhs: WalkZone, rhs: WalkZone) -> Bool {
            lhs.id == rhs.id
        }
    }

    /// The A10 motor stalls above roughly 15° of incline.
    static let walkGradeThreshold = tan(15.0 * Double.pi / 180)

    private(set) var state: State = .idle
    private(set) var routePolyline: MKPolyline?
    private(set) var searchResults: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func reset() {
        state = .idle
        routePolyline = nil
        searchResults = []
        completer.queryFragment = ""
    }

    // MARK: Search

    func updateSearch(_ text: String) {
        if text.isEmpty {
            searchResults = []
            completer.queryFragment = ""
        } else {
            completer.queryFragment = text
        }
    }

    func selectSearchResult(_ completion: MKLocalSearchCompletion) async {
        let request = MKLocalSearch.Request(completion: completion)
        let response = try? await MKLocalSearch(request: request).start()
        guard let item = response?.mapItems.first else {
            state = .failed("Couldn't find that place.")
            return
        }
        await plan(to: item.placemark.coordinate)
    }

    // MARK: Planning

    func plan(to destination: CLLocationCoordinate2D) async {
        TripRecorder.shared.requestPermission()
        guard let origin = TripRecorder.shared.lastLocation else {
            state = .failed("Allow location access first, so we know where you're starting from.")
            return
        }
        state = .loading

        do {
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin.coordinate))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
            request.transportType = .walking
            request.requestsAlternateRoutes = false

            let response = try await MKDirections(request: request).calculate()
            guard let route = response.routes.first else {
                state = .failed("No route found to that spot.")
                return
            }

            let points = Self.sample(route.polyline, count: 40)
            var elevations = await Self.fetchElevations(points)

            if elevations == nil {
                // Offline fallback: assume ~12 m of climb per kilometer.
                elevations = Self.linearFallback(points, metersPerKilometer: 12)
            }

            var ascent = 0.0
            var descent = 0.0
            var previous: Double?
            for elevation in elevations ?? [] {
                defer { previous = elevation }
                guard let previous else { continue }
                let delta = elevation - previous
                if delta > 0 { ascent += delta } else { descent -= delta }
            }

            // Walk zones: segments steeper than the A10's 15° stall point.
            var walkZones: [WalkZone] = []
            if let elevations, elevations.count == points.count, points.count >= 2 {
                for index in 1..<points.count {
                    let distance = Self.haversineMeters(from: points[index - 1], to: points[index])
                    guard distance > 8 else { continue }
                    let grade = (elevations[index] - elevations[index - 1]) / distance
                    if grade > Self.walkGradeThreshold {
                        walkZones.append(WalkZone(
                            start: points[index - 1],
                            end: points[index],
                            gradePercent: grade * 100,
                            lengthMeters: distance
                        ))
                    }
                }
            }

            routePolyline = route.polyline
            state = .ready(RidePlan(
                destination: destination,
                origin: origin.coordinate,
                routeDistanceMeters: route.distance,
                straightLineMeters: origin.distance(from: CLLocation(latitude: destination.latitude, longitude: destination.longitude)),
                ascentMeters: ascent,
                descentMeters: descent,
                points: points,
                sampledElevations: elevations ?? [],
                walkZones: walkZones
            ))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }


    // MARK: Helpers

    /// Evenly spaced coordinates along the route polyline.
    static func sample(_ polyline: MKPolyline, count: Int) -> [CLLocationCoordinate2D] {
        let total = polyline.pointCount
        guard total > 0 else { return [] }
        let raw = polyline.points()
        let target = max(2, min(count, total))
        var result: [CLLocationCoordinate2D] = []
        for i in 0..<target {
            let index = i * (total - 1) / max(1, target - 1)
            result.append(raw[index].coordinate)
        }
        return result
    }

    /// Batch elevation lookup (Open-Meteo, no API key, up to 100 points).
    static func fetchElevations(_ points: [CLLocationCoordinate2D]) async -> [Double]? {
        guard points.count >= 2, points.count <= 100 else { return nil }
        let latitudes = points.map { String(format: "%.5f", $0.latitude) }.joined(separator: ",")
        let longitudes = points.map { String(format: "%.5f", $0.longitude) }.joined(separator: ",")
        var components = URLComponents(string: "https://api.open-meteo.com/v1/elevation")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: latitudes),
            URLQueryItem(name: "longitude", value: longitudes)
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            struct Response: Decodable { let elevation: [Double] }
            let elevations = try JSONDecoder().decode(Response.self, from: data).elevation
            guard elevations.count == points.count else { return nil }
            return elevations
        } catch {
            return nil
        }
    }

    /// A gentle uphill ramp used when the elevation service is unreachable.
    static func linearFallback(_ points: [CLLocationCoordinate2D], metersPerKilometer: Double) -> [Double] {
        guard points.count >= 2 else { return [] }
        var result: [Double] = [0]
        var travelled = 0.0
        for i in 1..<points.count {
            travelled += Self.haversineMeters(from: points[i - 1], to: points[i])
            result.append(travelled / 1000 * metersPerKilometer)
        }
        return result
    }

    private static func haversineMeters(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    // MARK: Search completer

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        Task { @MainActor in
            self.searchResults = completer.results
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {}
}
