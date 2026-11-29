import Foundation
import CoreLocation
import Observation
import UserNotifications

/// Bring-your-own-key riding advisor. Knows the clock, the weather forecast and
/// sunrise/sunset, respects the user's own rules, and schedules a notification
/// at the best riding time plus a daily commute summary.
@MainActor
@Observable
final class AIAdvisor {
    static let shared = AIAdvisor()

    struct Plan: Codable, Equatable {
        var generatedAt: Date
        var bestTime: String
        var window: String
        var summary: String
        var advice: String
        var source: String
    }

    // MARK: Settings (persisted)

    var apiKey: String {
        didSet { Keychain.save(apiKey, account: "ai.apiKey") }
    }
    var baseURL: String {
        didSet { defaults.set(baseURL, forKey: "gogo.aiBaseURL") }
    }
    var model: String {
        didSet { defaults.set(model, forKey: "gogo.aiModel") }
    }
    var rules: String {
        didSet { defaults.set(rules, forKey: "gogo.aiRules") }
    }
    var summaryHour: Int {
        didSet { defaults.set(summaryHour, forKey: "gogo.aiSummaryHour"); rescheduleSummary() }
    }
    var summaryMinute: Int {
        didSet { defaults.set(summaryMinute, forKey: "gogo.aiSummaryMinute"); rescheduleSummary() }
    }

    // MARK: Output

    private(set) var lastPlan: Plan?
    private(set) var lastGenerated: Date?
    private(set) var isGenerating = false
    private(set) var lastError: String?
    private(set) var weatherLine: String?

    private let defaults = UserDefaults.standard

    private init() {
        apiKey = Keychain.read("ai.apiKey") ?? ""
        baseURL = defaults.string(forKey: "gogo.aiBaseURL") ?? "https://api.openai.com/v1"
        model = defaults.string(forKey: "gogo.aiModel") ?? "gpt-4o-mini"
        rules = defaults.string(forKey: "gogo.aiRules") ?? ""
        summaryHour = defaults.object(forKey: "gogo.aiSummaryHour") as? Int ?? 7
        summaryMinute = defaults.object(forKey: "gogo.aiSummaryMinute") as? Int ?? 30
        if let data = defaults.data(forKey: "gogo.aiLastPlan"),
           let plan = try? JSONDecoder().decode(Plan.self, from: data) {
            lastPlan = plan
            lastGenerated = plan.generatedAt
        }
    }

    var isConfigured: Bool { !apiKey.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Regenerates once a day (the "midnight" run) or when there is no plan.
    func refreshIfNeeded() async {
        if let lastGenerated, Calendar.current.isDateInToday(lastGenerated) { return }
        await generate()
    }

    func generate() async {
        guard !isGenerating else { return }
        isGenerating = true
        lastError = nil
        defer { isGenerating = false }

        let weather = await Self.fetchWeather()
        weatherLine = weather?.line

        let plan: Plan?
        if isConfigured {
            plan = await askModel(weather: weather)
        } else {
            plan = Self.fallbackPlan(weather: weather)
        }

        guard let plan else {
            lastError = "Couldn't build a plan. Check the API key or try again later."
            return
        }
        lastPlan = plan
        lastGenerated = plan.generatedAt
        if let data = try? JSONEncoder().encode(plan) {
            defaults.set(data, forKey: "gogo.aiLastPlan")

    // MARK: Weather

    struct Weather {
        var hourly: [(hour: String, temp: Double, precip: Int, wind: Double)]
        var sunrise: String
        var sunset: String
        var line: String
    }

    static func fetchWeather() async -> Weather? {
        let coordinate = TripRecorder.shared.lastLocation?.coordinate
            ?? CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", coordinate.longitude)),
            URLQueryItem(name: "hourly", value: "temperature_2m,precipitation_probability,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "sunrise,sunset"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "2")
        ]
        guard let url = components.url else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }

        struct Response: Decodable {
            struct Hourly: Decodable {
                let time: [String]
                let temperature_2m: [Double]
                let precipitation_probability: [Int]
                let wind_speed_10m: [Double]
            }
            struct Daily: Decodable {
                let sunrise: [String]
                let sunset: [String]
            }
            let hourly: Hourly
            let daily: Daily
        }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else { return nil }

        let count = min(decoded.hourly.time.count, 36)
        var hourly: [(String, Double, Int, Double)] = []
        for index in 0..<count {
            hourly.append((
                decoded.hourly.time[index],
                decoded.hourly.temperature_2m[index],
                decoded.hourly.precipitation_probability[index],
                decoded.hourly.wind_speed_10m[index]
            ))
        }
        let sunrise = decoded.daily.sunrise.first ?? "?"
        let sunset = decoded.daily.sunset.first ?? "?"
        let line = hourly.first.map {
            String(format: "%.0f°C · %d%% rain · %.0f km/h wind", $0.1, $0.2, $0.3)
        } ?? "No forecast"
        return Weather(hourly: hourly, sunrise: sunrise, sunset: sunset, line: line)
    }

        }
        await scheduleBestTimeNotification(plan)
        await ensureDailySummaryScheduled()
    }

    // MARK: Model call

    private func askModel(weather: Weather?) async -> Plan? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let now = formatter.string(from: Date())

        var context = "Now: \(now) (\(TimeZone.current.identifier))\n"
        if let weather {
            var lines: [String] = []
            for item in weather.hourly.prefix(24) {
                lines.append("\(item.hour): \(Int(item.temp))°C, \(item.precip)% rain, \(Int(item.wind)) km/h wind")
            }
            context += "Sunrise: \(weather.sunrise)\nSunset: \(weather.sunset)\nHourly:\n" + lines.joined(separator: "\n")
        }
        let userRules = rules.trimmingCharacters(in: .whitespacesAndNewlines)
        if !userRules.isEmpty {
            context += "\nRider rules (must be respected):\n\(userRules)"
        }

        let system = """
        You are GoGoBetter's riding advisor for a Phantomgogo A10 electric scooter (top speed 15.5 mph, 10 mile range).
        Use the provided clock, forecast and rider rules to pick the single best time in the next 24 hours to ride,
        and to summarise the rider's commute. Prefer dry, mild, low-wind daylight hours and never suggest riding in
        rain or storms or before sunrise / after sunset unless the rider's rules allow it.
        Reply with ONLY compact JSON and no markdown:
        {"bestTime":"HH:mm","window":"human readable window","summary":"one sentence about the ride conditions","advice":"one practical tip"}
        """

        let path = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions"
        guard let url = URL(string: path) else {
            lastError = "Invalid base URL."
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey.trimmingCharacters(in: .whitespaces))", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = [
            "model": model,
            "temperature": 0.4,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": context]
            ]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                lastError = "The AI service rejected the request."
                return nil
            }
            struct Completion: Decodable {
                struct Choice: Decodable {
                    struct Message: Decodable { let content: String }
                    let message: Message
                }
                let choices: [Choice]
            }
            guard let completion = try? JSONDecoder().decode(Completion.self, from: data),
                  let content = completion.choices.first?.message.content else {
                lastError = "Empty reply from the AI service."
                return nil
            }
            return Self.parsePlan(content)
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    static func parsePlan(_ content: String) -> Plan? {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
            text = String(text[start...end])
        }
        struct Payload: Decodable {
            let bestTime: String
            let window: String
            let summary: String
            let advice: String
        }
        guard let data = text.data(using: .utf8), let decoded = try? JSONDecoder().decode(Payload.self, from: data) else {
            return nil
        }
        return Plan(
            generatedAt: Date(),
            bestTime: decoded.bestTime,
            window: decoded.window,
            summary: decoded.summary,
            advice: decoded.advice,
            source: "ai"
        )
    }


    // MARK: Rule-based fallback (no API key)

    static func fallbackPlan(weather: Weather?) -> Plan? {
        let calendar = Calendar.current
        let now = Date()

        var bestHour: Int?
        var bestScore = Double.greatestFiniteMagnitude
        if let weather {
            for item in weather.hourly.prefix(24) {
                guard let date = Self.parseHour(item.hour), date > now else { continue }
                let hour = calendar.component(.hour, from: date)
                guard hour >= 6, hour <= 21 else { continue }
                let score = Double(item.precip) * 2 + abs(item.temp - 20) + item.wind * 0.5
                if score < bestScore {
                    bestScore = score
                    bestHour = hour
                }
            }
        }
        let hour = bestHour ?? 17
        let bestTime = String(format: "%02d:00", hour)
        let window = String(format: "%@ – %@", Self.formatHour(hour), Self.formatHour(hour + 2))
        let summary = weather.map {
            "Best window today looks like \(window) — \($0.line)."
        } ?? "Best window today looks like \(window). Add an API key for a forecast-aware plan."
        return Plan(
            generatedAt: Date(),
            bestTime: bestTime,
            window: window,
            summary: summary,
            advice: "Charge to at least 80% before you go and check tyre pressure first.",
            source: "weather"
        )
    }

    private static func parseHour(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: value)
    }

    private static func formatHour(_ hour: Int) -> String {
        let normalized = ((hour % 24) + 24) % 24
        let suffix = normalized >= 12 ? "pm" : "am"
        let display = normalized % 12 == 0 ? 12 : normalized % 12
        return "\(display)\(suffix)"
    }

    // MARK: Notifications

    private func notificationCenter() -> UNUserNotificationCenter {
        UNUserNotificationCenter.current()
    }

    func requestNotificationPermission() async {
        _ = try? await notificationCenter().requestAuthorization(options: [.alert, .sound, .badge])
    }

    private func scheduleBestTimeNotification(_ plan: Plan) async {
        await requestNotificationPermission()
        let center = notificationCenter()
        center.removePendingNotificationRequests(withIdentifiers: ["gogo.ai.besttime"])

        let parts = plan.bestTime.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return }
        var components = DateComponents()
        components.hour = parts[0]
        components.minute = parts[1]

        let content = UNMutableNotificationContent()
        content.title = "Ideal ride window"
        content.body = plan.summary
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: "gogo.ai.besttime", content: content, trigger: trigger)
        try? await center.add(request)
    }

    private func ensureDailySummaryScheduled() async {
        await requestNotificationPermission()
        let center = notificationCenter()
        center.removePendingNotificationRequests(withIdentifiers: ["gogo.ai.summary"])

        let content = UNMutableNotificationContent()
        content.title = "Your ride summary"
        content.body = lastPlan?.summary ?? "Check today's riding conditions in GoGoBetter."
        content.sound = .default

        var components = DateComponents()
        components.hour = summaryHour
        components.minute = summaryMinute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: "gogo.ai.summary", content: content, trigger: trigger)
        try? await center.add(request)
    }

    private func rescheduleSummary() {
        Task { await ensureDailySummaryScheduled() }
    }
}

