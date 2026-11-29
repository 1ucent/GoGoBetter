import Foundation
import UIKit
import Observation

/// A captured error, kept locally so testers can send it to the project's
/// GitHub issue tracker in one tap.
struct ReportedError: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var message: String
    var context: [String: String]
}

/// Collects errors and files them as GitHub issues using a token provided by
/// the user (Settings → Diagnostics).
@MainActor
@Observable
final class ErrorReporter {
    static let shared = ErrorReporter()

    private(set) var recent: [ReportedError] = []
    private(set) var isSending = false
    var lastSendStatus: String?

    /// `owner/repo` on GitHub where issues are created.
    var repo: String
    /// Personal access token with `issues: write` (kept in the Keychain).
    var token: String {
        didSet { Keychain.save(token, account: "github.token") }
    }
    var autoReportEnabled: Bool {
        didSet { defaults.set(autoReportEnabled, forKey: "gogo.autoReport") }
    }

    private let defaults = UserDefaults.standard
    private let logURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("error-log.json")

    private init() {
        repo = defaults.string(forKey: "gogo.githubRepo") ?? "1ucent/GoGoBetter"
        token = Keychain.read("github.token") ?? ""
        autoReportEnabled = defaults.bool(forKey: "gogo.autoReport")
        if let data = try? Data(contentsOf: logURL) {
            recent = (try? JSONDecoder().decode([ReportedError].self, from: data)) ?? []
        }
    }

    func setRepo(_ value: String) {
        repo = value.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(repo, forKey: "gogo.githubRepo")
    }

    /// Records an error and (when enabled) files it automatically.
    func record(_ message: String, context: [String: String] = [:]) {
        var enriched = context
        enriched["app"] = Self.appVersion
        enriched["ios"] = UIDevice.current.systemVersion
        enriched["device"] = UIDevice.current.model
        let entry = ReportedError(message: message, context: enriched)
        recent.insert(entry, at: 0)
        if recent.count > 50 { recent.removeLast(recent.count - 50) }
        save()
        if autoReportEnabled, !token.isEmpty {
            Task { _ = await send(entry) }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(recent) {
            try? data.write(to: logURL, options: .atomic)
        }
    }

    func clearLog() {
        recent = []
        save()
        lastSendStatus = nil
    }

    static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    // MARK: Filing

    /// Files a manual report (with an optional tester description).
    func report(description: String) async -> Bool {
        let trailer = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = recent.prefix(10).map { "- \($0.date.formatted(date: .abbreviated, time: .shortened)) — \($0.message)" }
        let body = """
        **Tester report**

        \(trailer.isEmpty ? "_No description provided._" : trailer)

        **Device**
        - App: \(Self.appVersion)
        - iOS: \(UIDevice.current.systemVersion) (\(UIDevice.current.model))

        **Recent errors**
        \(lines.isEmpty ? "_None recorded._" : lines.joined(separator: "\n"))

        _Filed from GoGoBetter._
        """
        let entry = ReportedError(message: trailer.isEmpty ? "Tester report" : trailer, context: [:])
        let title = "Tester report: \(trailer.isEmpty ? "GoGoBetter" : String(trailer.prefix(60)))"
        return await send(entry, body: body, title: title)
    }

    private func send(_ entry: ReportedError, body: String? = nil, title: String? = nil) async -> Bool {
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRepo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty, trimmedRepo.contains("/") else {
            lastSendStatus = "Add a GitHub token and repo first."
            return false
        }
        guard let url = URL(string: "https://api.github.com/repos/\(trimmedRepo)/issues") else {
            lastSendStatus = "Invalid repo."
            return false
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(trimmedToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let contextLines = entry.context.map { "- \($0.key): \($0.value)" }.sorted().joined(separator: "\n")
        let issueBody = body ?? """
        **Auto-reported error**

        ```
        \(entry.message)
        ```

        **Context**
        \(contextLines)
        """
        let payload: [String: Any] = [
            "title": title ?? "Error: \(String(entry.message.prefix(80)))",
            "body": issueBody
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        isSending = true
        defer { isSending = false }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            if (200..<300).contains(http.statusCode) {
                let number = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["number"] as? Int
                lastSendStatus = number.map { "Filed as issue #\($0)" } ?? "Report filed."
                Haptics.success()
                return true
            }
            lastSendStatus = "GitHub said \(http.statusCode). Check the token's issues permission."
            Haptics.error()
            return false
        } catch {
            lastSendStatus = error.localizedDescription
            Haptics.error()
            return false
        }
    }
}

