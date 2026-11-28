import Foundation
import GogoKit

/// Result of a GOGO account sign-in.
struct AuthSession: Sendable, Equatable {
    let token: String
    let email: String
}

enum AuthError: LocalizedError, Equatable {
    case invalidEmail
    case weakPassword
    case invalidCredentials
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .invalidEmail: return "Enter a valid email address."
        case .weakPassword: return "Use at least 6 characters with upper case, lower case and a number."
        case .invalidCredentials: return "Wrong email or password."
        case .notConfigured: return "Sign-in is not configured in this build."
        }
    }
}

/// The official app's password rule (`RegexConst.REGEX_PASSWORD`).
enum PasswordPolicy {
    static func isValid(_ password: String) -> Bool {
        guard password.count >= 6 else { return false }
        guard password.contains(where: \.isUppercase) else { return false }
        guard password.contains(where: \.isLowercase) else { return false }
        guard password.contains(where: \.isNumber) else { return false }
        return true
    }
}

protocol AuthService: Sendable {
    func signIn(email: String, password: String) async throws -> AuthSession
}

/// Real sign-in against `https://app.phantomgogo.com` (`POST user/login`).
struct RemoteAuthService: AuthService {
    var client: AccountClient = AccountClient()

    func signIn(email: String, password: String) async throws -> AuthSession {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = try await client.login(email: trimmed, password: password)
        return AuthSession(token: token, email: trimmed)
    }
}

/// Offline stand-in used by previews and the simulator (never hits the network).
struct LocalPreviewAuthService: AuthService {
    func signIn(email: String, password: String) async throws -> AuthSession {
        try await Task.sleep(nanoseconds: 400_000_000)
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("@"), trimmed.contains(".") else { throw AuthError.invalidEmail }
        guard !password.isEmpty else { throw AuthError.invalidCredentials }
        return AuthSession(token: "local-preview-token", email: trimmed)
    }
}

