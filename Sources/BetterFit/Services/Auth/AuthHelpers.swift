import Foundation

#if canImport(CryptoKit)
import CryptoKit
#endif

// MARK: - Apple Nonce

/// Nonce pair for Sign in with Apple: send the hash to Apple and the raw value to Supabase.
public enum AppleSignInNonce {
    public static func random(length: Int = 32) -> String {
        precondition(length > 0)
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        // SystemRandomNumberGenerator is cryptographically secure on supported platforms.
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).compactMap { _ in charset.randomElement(using: &generator) })
    }

    #if canImport(CryptoKit)
    public static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    #endif
}

// MARK: - Email Validation

public enum EmailAuthValidator {
    public static let minimumPasswordLength = 6

    public enum Issue: Error, LocalizedError, Equatable {
        case invalidEmail
        case missingPassword
        case shortPassword

        public var errorDescription: String? {
            switch self {
            case .invalidEmail: return "Please enter a valid email"
            case .missingPassword: return "Please enter your password"
            case .shortPassword:
                return "Password must be at least \(minimumPasswordLength) characters"
            }
        }
    }

    public static func normalized(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func validate(email: String) -> Issue? {
        let address = normalized(email)
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !address.contains(where: \.isWhitespace) else {
            return .invalidEmail
        }
        let domain = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        return domain.count > 1 && domain.allSatisfy { !$0.isEmpty } ? nil : .invalidEmail
    }

    /// Length is only enforced for new passwords so older accounts can still sign in.
    public static func validate(email: String, password: String, isSignUp: Bool) -> Issue? {
        if let issue = validate(email: email) { return issue }
        if password.isEmpty { return .missingPassword }
        return isSignUp ? validate(newPassword: password) : nil
    }

    public static func validate(newPassword: String) -> Issue? {
        newPassword.count < minimumPasswordLength ? .shortPassword : nil
    }
}

// MARK: - Apple Display Name

public enum AppleDisplayNameFormatter {
    public static func string(from components: PersonNameComponents?) -> String? {
        guard let components else { return nil }
        #if canImport(Darwin)
        let name = PersonNameComponentsFormatter().string(from: components)
        #else
        let name = [components.givenName, components.familyName].compactMap { $0 }.joined(separator: " ")
        #endif
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Account State

/// Platform-independent mirror of `ASAuthorizationAppleIDProvider.CredentialState`.
public enum AppleCredentialStatus: Sendable {
    case authorized
    case revoked
    case notFound
    case transferred

    public var requiresSignOut: Bool { self == .revoked || self == .notFound }
}

public enum AuthProviderLabel {
    public static let guest = "Guest"

    public static func label(for provider: String?) -> String {
        switch provider {
        case "apple": return "Apple"
        case "google": return "Google"
        case "email": return "Email"
        default: return "Account"
        }
    }
}

public enum AccountDeletionResult: Equatable, Sendable {
    /// The server account and this device's account data were removed.
    case deleted
    /// The server has no deletion function. The account still exists there.
    case deviceDataRemovedOnly
}

public enum AuthServiceError: Error, LocalizedError, Equatable {
    case notSignedIn

    public var errorDescription: String? { "You're not signed in." }
}
