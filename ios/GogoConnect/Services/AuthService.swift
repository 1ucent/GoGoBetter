import Foundation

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
        case .notConfigured: return "Sign-in is not wired to the backend in this build."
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

/// Sign-in surface used by the UI.
///
/// `LocalPreviewAuthService` keeps the flow demoable end-to-end (and is what the
/// localhost preview mirrors). The production implementation is a thin client for
/// `POST user/login` -> `GET user?version=1` -> `GET bike/user/list`, exactly as
/// documented in `docs/02-ACCOUNT-API.md`; it is intentionally not enabled until
/// the network layer lands.
protocol AuthService: Sendable {
    func signIn(email: String, password: String) async throws -> AuthSession
}

struct LocalPreviewAuthService: AuthService {
    func signIn(email: String, password: String) async throws -> AuthSession {
        try await Task.sleep(nanoseconds: 550_000_000)
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("@"), trimmed.contains(".") else { throw AuthError.invalidEmail }
        guard !password.isEmpty else { throw AuthError.invalidCredentials }
        return AuthSession(token: "local-preview-token", email: trimmed)
    }
}
