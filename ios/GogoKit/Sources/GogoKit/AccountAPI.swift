import Foundation

/// Minimal client for the GOGO backend (`https://app.phantomgogo.com`).
///
/// Guardrails for an unofficial third-party client:
/// * the base URL and the three endpoints are hard-coded — there is no way to
///   forward a request anywhere else,
/// * every request is identified as `GoGoConnect-Unofficial/1.0`,
/// * requests are rate limited and backed off exponentially after failures so
///   Phantomgogo's servers are never hammered,
/// * profile and scooter responses are cached so the app still works offline,
/// * credentials and tokens are never logged.
public final class AccountClient: @unchecked Sendable {
    public static let userAgent = "GoGoConnect-Unofficial/1.0"
    public static let defaultBaseURL = URL(string: "https://app.phantomgogo.com")!

    /// The only three endpoints this client may ever call.
    public enum Endpoint: String, Sendable, CaseIterable {
        case login = "user/login"
        case profile = "user?version=1"
        case scooters = "bike/user/list"
    }

    private let baseURL: URL
    private let session: URLSession
    private let limiter = RequestLimiter()
    private let cache = AccountCache()

    public init(session: URLSession = .shared) {
        self.baseURL = AccountClient.defaultBaseURL
        self.session = session
    }

    // MARK: Endpoints

    /// `POST user/login` — email + password (type 1). Returns the bearer token.
    /// The password lives only in this request body, never on disk or in logs.
    public func login(email: String, password: String) async throws -> String {
        struct Body: Encodable {
            let email: String
            let password: String
            let phone: String? = nil
            let code: String? = nil
            let type: Int = 1
            let version: Int = 0
        }
        struct Payload: Decodable { let token: String }
        let payload: Payload = try await send(
            .login,
            method: "POST",
            body: try JSONEncoder().encode(Body(email: email, password: password))
        )
        return payload.token
    }

    /// `GET user?version=1` — the signed-in account (cached for offline use).
    public func user(token: String) async throws -> AccountUser {
        let user: AccountUser = try await send(.profile, method: "GET", token: token)
        cache.save(user: user)
        return user
    }

    /// `GET bike/user/list` — scooters bound to the account (includes the BLE MAC).
    public func scooters(token: String) async throws -> [AccountScooter] {
        let scooters: [AccountScooter] = try await send(.scooters, method: "GET", token: token)
        cache.save(scooters: scooters)
        return scooters
    }

    // MARK: Offline cache

    public func cachedUser() -> AccountUser? { cache.load().user }

    public func cachedScooters() -> [AccountScooter]? { cache.load().scooters }

    /// Called by "Log out & wipe session".
    public func wipeCache() { cache.clear() }
}

// MARK: - DTOs

public struct AccountUser: Codable, Sendable, Equatable {
    public let id: String?
    public let email: String?
    public let phone: String?
    public let name: String?
    public let nickName: String?
    public let headImg: String?
}

public struct AccountScooter: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let carName: String?
    public let bluetooth: String?
    public let modelId: String?
    public let modelCode: String?
    public let img: String?
}

// MARK: - Errors

public enum AccountError: LocalizedError, Equatable {
    case api(code: Int, message: String)
    case transport(String)
    case decoding
    case unauthorised
    case forbidden
    case rateLimited(retryAfter: TimeInterval?)
    case offline

    public var errorDescription: String? {
        switch self {
        case .api(let code, let message):
            switch code {
            case 50022: return "Wrong email or password."
            case 3001: return "Your session expired. Please sign in again."
            default: return message.isEmpty ? "Server error \(code)." : message
            }
        case .transport(let detail):
            return "Network error: \(detail)"
        case .decoding:
            return "The server sent an unexpected response. Bluetooth controls still work."
        case .unauthorised:
            return "Your session expired. Please sign in again — Bluetooth controls still work."
        case .forbidden:
            return "Phantomgogo refused this request for this account."
        case .rateLimited(let retryAfter):
            if let retryAfter {
                return "Phantomgogo is rate limiting this device. Try again in \(Int(retryAfter.rounded())) s. Bluetooth controls still work."
            }
            return "Phantomgogo is rate limiting this device. Please wait a minute. Bluetooth controls still work."
        case .offline:
            return "Can't reach Phantomgogo right now. Showing saved scooter info — Bluetooth controls still work."
        }
    }

    /// The account endpoints signal "not signed in" with code 3001, or HTTP 401.
    public var isUnauthorised: Bool {
        switch self {
        case .api(let code, _): return code == 3001
        case .unauthorised: return true
        default: return false
        }
    }

    /// True when retrying later might help.
    public var isRetryable: Bool {
        switch self {
        case .transport, .rateLimited, .offline: return true
        default: return false
        }
    }
}

// MARK: - Transport

private extension AccountClient {
    struct Envelope<T: Decodable>: Decodable {
        let code: Int
        let message: String?
        let data: T?
    }

    func send<T: Decodable>(
        _ endpoint: Endpoint,
        method: String,
        body: Data? = nil,
        token: String? = nil
    ) async throws -> T {
        // Endpoint allowlist: the path can only come from `Endpoint`, so no
        // dynamic URL or endpoint injection is possible.
        guard let url = URL(string: endpoint.rawValue, relativeTo: baseURL) else {
            throw AccountError.transport("bad URL")
        }

        try await limiter.waitForTurn()

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(AccountClient.userAgent, forHTTPHeaderField: "User-Agent")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            await limiter.recordFailure(retryAfter: nil)
            throw AccountError.offline
        }

        guard let http = response as? HTTPURLResponse else {
            throw AccountError.transport("no HTTP response")
        }

        switch http.statusCode {
        case 200...299:
            await limiter.recordSuccess()
        case 401:
            await limiter.recordSuccess()
            throw AccountError.unauthorised
        case 403:
            await limiter.recordSuccess()
            throw AccountError.forbidden
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap { TimeInterval($0) }
            await limiter.recordFailure(retryAfter: retryAfter)
            throw AccountError.rateLimited(retryAfter: retryAfter ?? 60)
        default:
            await limiter.recordFailure(retryAfter: nil)
            throw AccountError.transport("HTTP \(http.statusCode)")
        }

        let envelope: Envelope<T>
        do {
            envelope = try JSONDecoder().decode(Envelope<T>.self, from: data)
        } catch {
            throw AccountError.decoding
        }

        guard envelope.code == 200 else {
            throw AccountError.api(code: envelope.code, message: envelope.message ?? "")
        }
        guard let payload = envelope.data else {
            throw AccountError.decoding
        }
        return payload
    }
}

// MARK: - Rate limiting & backoff

/// Serialises account requests: at most one every `minimumInterval`, plus an
/// exponential cooldown after failures (2 s, 4 s, 8 s … capped at 60 s) so the
/// app can never spam Phantomgogo's API or trip a ban.
actor RequestLimiter {
    private let minimumInterval: TimeInterval = 1.0
    private var lastRequestAt: Date?
    private var cooldownUntil: Date?
    private var consecutiveFailures = 0

    func waitForTurn() async throws {
        if let cooldownUntil, cooldownUntil > Date() {
            let delay = cooldownUntil.timeIntervalSinceNow
            if delay > 0 {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            self.cooldownUntil = nil
        }
        if let lastRequestAt {
            let elapsed = Date().timeIntervalSince(lastRequestAt)
            if elapsed < minimumInterval {
                try await Task.sleep(nanoseconds: UInt64((minimumInterval - elapsed) * 1_000_000_000))
            }
        }
        lastRequestAt = Date()
    }

    func recordSuccess() {
        consecutiveFailures = 0
        cooldownUntil = nil
    }

    func recordFailure(retryAfter: TimeInterval?) {
        consecutiveFailures += 1
        let exponential = min(60, pow(2, Double(consecutiveFailures)))
        let delay = min(60, max(1, retryAfter ?? exponential))
        cooldownUntil = Date().addingTimeInterval(delay)
    }
}

// MARK: - Offline cache

/// Stores the last profile / scooter list so the app still knows the scooter
/// name and BLE MAC when Phantomgogo's API is unreachable. Never stores tokens.
struct AccountCache {
    struct Snapshot: Codable {
        var user: AccountUser?
        var scooters: [AccountScooter]?
        var savedAt: Date?
    }

    private var url: URL {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("account-cache.json")
    }

    func load() -> Snapshot {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        else { return Snapshot() }
        // A week-old MAC is still useful; older than that and we ask again.
        if let savedAt = snapshot.savedAt, Date().timeIntervalSince(savedAt) > 7 * 24 * 3600 {
            return Snapshot()
        }
        return snapshot
    }

    func save(user: AccountUser) {
        var snapshot = load()
        snapshot.user = user
        snapshot.savedAt = Date()
        write(snapshot)
    }

    func save(scooters: [AccountScooter]) {
        var snapshot = load()
        snapshot.scooters = scooters
        snapshot.savedAt = Date()
        write(snapshot)
    }

    func clear() {
        try? FileManager.default.removeItem(at: url)
    }

    private func write(_ snapshot: Snapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
