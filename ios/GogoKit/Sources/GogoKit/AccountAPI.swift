import Foundation

/// Minimal client for the GOGO backend (`https://app.phantomgogo.com`).
/// Endpoints and payloads documented in `docs/02-ACCOUNT-API.md`.
public final class AccountClient: @unchecked Sendable {
    public static let defaultBaseURL = URL(string: "https://app.phantomgogo.com")!

    private let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL = AccountClient.defaultBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    // MARK: Endpoints

    /// `POST user/login` — email + password (type 1). Returns the bearer token.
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
            path: "user/login",
            method: "POST",
            body: try JSONEncoder().encode(Body(email: email, password: password))
        )
        return payload.token
    }

    /// `GET user?version=1` — the signed-in account.
    public func user(token: String) async throws -> AccountUser {
        try await send(path: "user?version=1", method: "GET", token: token)
    }

    /// `GET bike/user/list` — scooters bound to the account (includes the BLE MAC).
    public func scooters(token: String) async throws -> [AccountScooter] {
        try await send(path: "bike/user/list", method: "GET", token: token)
    }
}

// MARK: - DTOs

public struct AccountUser: Decodable, Sendable, Equatable {
    public let id: String?
    public let email: String?
    public let phone: String?
    public let name: String?
    public let nickName: String?
    public let headImg: String?
}

public struct AccountScooter: Decodable, Sendable, Identifiable, Equatable {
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
            return "Unexpected response from the server."
        }
    }

    /// The account endpoints signal "not signed in" with code 3001.
    public var isUnauthorised: Bool {
        if case .api(let code, _) = self { return code == 3001 }
        return false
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
        path: String,
        method: String,
        body: Data? = nil,
        token: String? = nil
    ) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw AccountError.transport("bad URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("GOGO-Connect/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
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
            throw AccountError.transport(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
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
