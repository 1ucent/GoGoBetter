import SwiftUI
import MapKit
import GogoKit

/// Trips tab: recorded ride paths with per-trip details, plus a ride planner —
/// pick a destination and the app tells you whether the battery will get you
/// there (and back), hills included.
struct TripsView: View {
    @Environment(ScooterStore.self) private var store
    @State private var recorder = TripRecorder.shared
    @State private var mode: Mode = .recorded

    enum Mode: String, CaseIterable {
        case recorded
        case plan

        var title: String {
            switch self {
            case .recorded: return "Recorded"
            case .plan: return "Plan a ride"
            }
        }
    }

    var body: some View {
        VStack(spacing: Tokens.Space.s12) {
            header

            GlassSegmented(
                options: Mode.allCases,
                selection: mode,
                label: { $0.title },
                accent: store.accentColor
            ) { mode = $0 }

            switch mode {
            case .recorded: recordedContent
            case .plan: RidePlanView()
            }
        }
        .padding(.horizontal, Tokens.Space.s20)
        .padding(.top, Tokens.Space.s12)
        .padding(.bottom, Tokens.Space.s24)
        .background(AppBackground())
        .task { recorder.requestPermission() }
    }

    private var recordedContent: some View {
        VStack(spacing: Tokens.Space.s12) {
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

// MARK: - Ride planner

/// Pick a destination (tap the map or search) and see whether the battery
/// gets you there — and back — with the hill penalty applied.
struct RidePlanView: View {
    @Environment(ScooterStore.self) private var store
    @State private var planner = RidePlanner()
    @State private var searchDraft = ""
    @State private var camera: MapCameraPosition = .automatic
    @State private var planBattery: Double = 0
    @State private var chargingMode = false

    var body: some View {
        VStack(spacing: Tokens.Space.s12) {
            searchBar

            MapReader { proxy in
                Map(position: $camera) {
                    if TripRecorder.shared.isLocationAuthorized {
                        UserAnnotation()
                    }
                    if let polyline = planner.routePolyline {
                        MapPolyline(polyline)
                            .stroke(store.accentColor, lineWidth: 3)
                    }
                    if case .ready(let plan) = planner.state {
                        ForEach(plan.walkZones) { zone in
                            MapPolyline(coordinates: [zone.start, zone.end])
                                .stroke(Tokens.Colors.red, lineWidth: 5)
                        }
                    }
                    if let destination = plannedDestination {
                        Annotation("Destination", coordinate: destination) {
                            MaterialIcon(name: "place", size: 30, color: store.accentColor)
                        }
                    }
                }
                .gesture(
                    SpatialTapGesture().onEnded { value in
                        guard let coordinate = proxy.convert(value.location, from: .local) else { return }
                        Task { await planner.plan(to: coordinate) }
                    }
                )
            }
            .frame(maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radii.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Tokens.Radii.card, style: .continuous)
                    .strokeBorder(Tokens.Colors.stroke, lineWidth: 1)
            }

            resultPanel
        }
        .onChange(of: planner.state) { _, state in
            guard case .ready(let plan) = state else { return }
            let mid = CLLocationCoordinate2D(
                latitude: (plan.origin.latitude + plan.destination.latitude) / 2,
                longitude: (plan.origin.longitude + plan.destination.longitude) / 2
            )
            camera = .region(MKCoordinateRegion(
                center: mid,
                span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
            ))
        }
        .task {
            if planBattery == 0 {
                planBattery = store.batteryPercent > 0 ? Double(store.batteryPercent) : 100
            }
        }
    }

    private var plannedDestination: CLLocationCoordinate2D? {
        if case .ready(let plan) = planner.state { return plan.destination }
        return nil
    }

    // MARK: Search

    private var searchBar: some View {
        VStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.s8) {
                MaterialIcon(name: "search", size: 16, color: Tokens.Colors.textFaint)
                TextField("Where to?", text: $searchDraft)
                    .font(.system(size: Tokens.Fonts.body))
                    .foregroundStyle(Tokens.Colors.text)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onChange(of: searchDraft) { _, text in planner.updateSearch(text) }
            }
            .padding(Tokens.Space.s12)
            .glassSurface(cornerRadius: Tokens.Radii.card)

            if !planner.searchResults.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(planner.searchResults.prefix(5)), id: \.self) { result in
                            Button {
                                searchDraft = ""
                                Task { await planner.selectSearchResult(result) }
                            } label: {
                                HStack {
                                    MaterialIcon(name: "place", size: 14, color: Tokens.Colors.textFaint)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(result.title)
                                            .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                                            .foregroundStyle(Tokens.Colors.text)
                                        Text(result.subtitle)
                                            .font(.system(size: Tokens.Fonts.micro))
                                            .foregroundStyle(Tokens.Colors.textDim)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, Tokens.Space.s12)
                                .padding(.vertical, Tokens.Space.s8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 180)
                .glassSurface(cornerRadius: Tokens.Radii.card)
            }
        }
    }


    // MARK: Result

    @ViewBuilder
    private var resultPanel: some View {
        switch planner.state {
        case .idle:
            hintCard
        case .loading:
            HStack {
                ProgressView()
                Text("Planning route…")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textDim)
            }
            .padding(Tokens.Space.s16)
            .frame(maxWidth: .infinity)
            .glassSurface(cornerRadius: Tokens.Radii.card)
        case .failed(let message):
            failedCard(message)
        case .ready(let plan):
            planCard(plan)
        }
    }

    private var hintCard: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text("Where are you going?")
                .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
            Text("Tap anywhere on the map or search for a place. GoGoBetter works out the route, the hills, and whether your battery gets you there and back.")
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s14)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private func failedCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            Text(message)
                .font(.system(size: Tokens.Fonts.caption))
                .foregroundStyle(Tokens.Colors.yellow)
                .fixedSize(horizontal: false, vertical: true)
            Button("Try again") { planner.reset() }
                .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                .tint(store.accentColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s14)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }


    // MARK: Verdicts

    private struct Verdict {
        let makeIt: Bool
        let text: String
        let color: Color
    }

    private func planCard(_ plan: RidePlanner.RidePlan) -> some View {
        let result = verdicts(for: plan)
        return VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Destination")
                        .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.textFaint)
                    Text(store.unit.formattedDistance(kilometers: plan.routeDistanceMeters / 1000, fractionDigits: 1))
                        .font(.system(size: Tokens.Fonts.headline, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.text)
                    Text(String(format: "%.1f km as the crow flies", plan.straightLineMeters / 1000))
                        .font(.system(size: Tokens.Fonts.micro))
                        .foregroundStyle(Tokens.Colors.textDim)
                }
                Spacer()
                Button("Clear") { planner.reset() }
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .tint(store.accentColor)
            }

            HStack(spacing: Tokens.Space.s16) {
                miniStat("Climb", String(format: "%.0f m", plan.ascentMeters))
                miniStat("Gear", store.snapshot.gear.label)
                miniStat("Stops", result.chargeStops.map { "\($0.needed)" } ?? "—")
            }

            HStack(spacing: Tokens.Space.s8) {
                Text("Battery")
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.textDim)
                Slider(value: $planBattery, in: 5...100, step: 5)
                Text("\(Int(planBattery))%")
                    .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Colors.text)
                    .frame(width: 40, alignment: .trailing)
            }

            Toggle(isOn: $chargingMode) {
                Text("Charging mode — plan stops at 10%")
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textDim)
            }
            .tint(store.accentColor)

            verdictRow(title: "One way", verdict: result.oneWay)
            verdictRow(title: "There and back", verdict: result.roundTrip)

            if let stops = result.chargeStops {
                verdictRow(
                    title: "Charge stops",
                    verdict: Verdict(makeIt: stops.needed == 0, text: stops.text, color: stops.color)
                )
            }

            if !plan.walkZones.isEmpty {
                let steepest = Int(plan.walkZones.map(\.gradePercent).max() ?? 0)
                let length = Int(plan.walkZones.reduce(0) { $0 + $1.lengthMeters })
                HStack(spacing: Tokens.Space.s8) {
                    MaterialIcon(name: "directions_walk", size: 16, color: Tokens.Colors.yellow)
                    Text("\(plan.walkZones.count) walk zone(s) — steepest \(steepest)% · \(length) m on foot")
                        .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                        .foregroundStyle(Tokens.Colors.yellow)
                }
            }

            if let suggestion = result.suggestion {
                Text(suggestion)
                    .font(.system(size: Tokens.Fonts.caption))
                    .foregroundStyle(Tokens.Colors.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s14)
        .glassSurface(cornerRadius: Tokens.Radii.card)
    }

    private func miniStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: Tokens.Fonts.micro, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textFaint)
            Text(value)
                .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
        }
    }

    private func verdictRow(title: String, verdict: Verdict) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            MaterialIcon(
                name: verdict.makeIt ? "check_circle" : "cancel",
                size: 16,
                color: verdict.color
            )
            Text(title)
                .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                .foregroundStyle(Tokens.Colors.text)
            Spacer()
            Text(verdict.text)
                .font(.system(size: Tokens.Fonts.caption, weight: .semibold))
                .foregroundStyle(verdict.color)
                .multilineTextAlignment(.trailing)
        }
    }

    private struct ChargeStopPlan {
        var needed: Int
        var text: String
        var color: Color
    }

    /// Uses the A10 estimator with the chosen battery + planned climb to answer
    /// the only question that matters: does the battery make it?
    private func verdicts(
        for plan: RidePlanner.RidePlan
    ) -> (oneWay: Verdict, roundTrip: Verdict, suggestion: String?, chargeStops: ChargeStopPlan?) {
        let oneWayMiles = plan.routeDistanceMeters / 1000 * 0.621371
        let estimate = A10RangeEstimator.estimate(
            batteryPercent: planBattery,
            gear: store.snapshot.gear,
            elevationGainMeters: plan.ascentMeters
        )

        func verdict(needed: Double) -> Verdict {
            let spare = estimate.miles - needed
            if spare >= 0 {
                return Verdict(
                    makeIt: true,
                    text: String(format: "Make it · %.1f mi spare", spare),
                    color: Tokens.Colors.green
                )
            }
            return Verdict(
                makeIt: false,
                text: String(format: "%.1f mi short", -spare),
                color: Tokens.Colors.red
            )
        }

        let oneWay = verdict(needed: oneWayMiles)
        let roundTrip = verdict(needed: oneWayMiles * 2)

        // Charging mode: ride until 10%, charge, repeat.
        var chargeStops: ChargeStopPlan?
        if chargingMode {
            let floor = A10RangeEstimator.estimate(
                batteryPercent: 10,
                gear: store.snapshot.gear,
                elevationGainMeters: plan.ascentMeters
            ).miles
            let usable = max(0.2, estimate.miles - floor)
            let total = oneWayMiles * 2
            let needed = max(0, Int(ceil(total / usable)) - 1)
            if needed == 0 {
                chargeStops = ChargeStopPlan(needed: 0, text: "Not needed", color: Tokens.Colors.green)
            } else {
                chargeStops = ChargeStopPlan(
                    needed: needed,
                    text: String(format: "%d stop(s) · every %.1f mi", needed, usable),
                    color: needed <= 2 ? Tokens.Colors.green : Tokens.Colors.yellow
                )
            }
        }

        var suggestion: String?
        if !roundTrip.makeIt {
            let lowEstimate = A10RangeEstimator.estimate(
                batteryPercent: planBattery,
                gear: .low,
                elevationGainMeters: plan.ascentMeters
            )
            if lowEstimate.miles >= oneWayMiles * 2 {
                suggestion = "Ride in gear L (Walk Mode) and you'll cover the round trip."
            } else {
                suggestion = "Even gear L won't cover the round trip — charge up first or turn on charging mode."
            }
        } else if !oneWay.makeIt {
            suggestion = "You can get there, but plan a charge for the way back."
        }
        return (oneWay, roundTrip, suggestion, chargeStops)
    }
}

#Preview {
    RidePlanView().environment(ScooterStore())
}

