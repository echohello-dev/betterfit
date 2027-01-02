#if canImport(Combine)
import Combine
#endif
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Supabase

#if canImport(AuthenticationServices)
import AuthenticationServices
#endif

/// Manages account sessions and shares the authenticated client with cloud persistence.
@MainActor
public final class AuthService {
    private let client: SupabaseClient
    #if canImport(Combine)
    @Published public private(set) var user: AuthenticatedUser?
    #else
    public private(set) var user: AuthenticatedUser?
    #endif

    /// How the current session was established, e.g. "Apple" or "Guest".
    public private(set) var authProviderLabel = AuthProviderLabel.guest
    public private(set) var displayName: String?

    private let userDefaults: UserDefaults
    private let storageRoot: URL?
    private let credentialState: (String) async -> AppleCredentialStatus?

    public var isAuthenticated: Bool { user != nil }
    public var isGuest: Bool { user == nil }

    public init(supabaseURL: URL, supabaseAnonKey: String, userDefaults: UserDefaults = .standard) {
        #if os(Linux) || os(Android)
        client = SupabaseClient(
            supabaseURL: supabaseURL,
            supabaseKey: supabaseAnonKey,
            options: .init(auth: .init(storage: InMemoryAuthStorage()))
        )
        #else
        client = SupabaseClient(supabaseURL: supabaseURL, supabaseKey: supabaseAnonKey)
        #endif
        self.userDefaults = userDefaults
        storageRoot = Self.defaultStorageRoot
        credentialState = Self.appleCredentialStatus
    }

    /// Test seam for the network, session storage, local files and Apple's credential service.
    init(
        supabaseURL: URL,
        supabaseAnonKey: String,
        session: URLSession,
        storage: any AuthLocalStorage,
        userDefaults: UserDefaults,
        storageRoot: URL?,
        credentialState: @escaping (String) async -> AppleCredentialStatus?
    ) {
        client = SupabaseClient(
            supabaseURL: supabaseURL,
            supabaseKey: supabaseAnonKey,
            options: .init(auth: .init(storage: storage), global: .init(session: session))
        )
        self.userDefaults = userDefaults
        self.storageRoot = storageRoot
        self.credentialState = credentialState
    }

    // MARK: - Session Management

    public func restoreSession() async {
        do {
            setSignedIn(try await client.auth.session.user)
        } catch {
            continueAsGuest()
        }
    }

    /// Observe session changes for the lifetime of the calling task.
    public func listenForSessionChanges() async {
        for await (event, session) in client.auth.authStateChanges {
            switch event {
            case .signedIn, .initialSession, .tokenRefreshed, .userUpdated, .passwordRecovery:
                if let session { setSignedIn(session.user) } else { continueAsGuest() }
            case .signedOut:
                continueAsGuest()
            default:
                break
            }
        }
    }

    public func continueAsGuest() {
        authProviderLabel = AuthProviderLabel.guest
        displayName = nil
        user = nil
    }

    public func signOut() async throws {
        try await client.auth.signOut()
        continueAsGuest()
    }

    // MARK: - Sign In

    public func signInWithApple(
        idToken: String,
        nonce: String,
        fullName: PersonNameComponents? = nil,
        appleUserID: String? = nil
    ) async throws {
        // Apple sends the name only once, so keep it before a request that can fail.
        if let appleUserID, let name = AppleDisplayNameFormatter.string(from: fullName) {
            userDefaults.set(name, forKey: Keys.appleName(appleUserID))
        }
        let session = try await client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)
        )
        if let appleUserID {
            userDefaults.set(appleUserID, forKey: Keys.appleUserID(session.user.id))
        }
        setSignedIn(session.user)

        let name = AppleDisplayNameFormatter.string(from: fullName)
            ?? (session.user.userMetadata["full_name"] == nil ? displayName : nil)
        guard let name else { return }
        displayName = name
        // Best effort: the local copy above still names the account if this fails.
        _ = try? await client.auth.update(user: UserAttributes(data: ["full_name": .string(name)]))
    }

    #if canImport(AuthenticationServices)
    @available(tvOS 16.0, *)
    public func signInWithGoogle(redirectTo: URL) async throws {
        let session = try await client.auth.signInWithOAuth(provider: .google, redirectTo: redirectTo)
        setSignedIn(session.user)
    }
    #endif

    public func handleOAuthCallback(url: URL) async throws {
        let session = try await client.auth.session(from: url)
        setSignedIn(session.user)
    }

    public func signInWithEmail(email: String, password: String) async throws {
        let session = try await client.auth.signIn(
            email: EmailAuthValidator.normalized(email), password: password)
        setSignedIn(session.user)
    }

    // MARK: - Email Account

    /// Create an account. It stays signed out until confirmed when confirmations are enabled.
    public func signUpWithEmail(email: String, password: String) async throws {
        if let issue = EmailAuthValidator.validate(email: email, password: password, isSignUp: true) {
            throw issue
        }
        let response = try await client.auth.signUp(
            email: EmailAuthValidator.normalized(email), password: password)
        if let session = response.session {
            setSignedIn(session.user)
        }
    }

    public func resetPassword(email: String, redirectTo: URL?) async throws {
        if let issue = EmailAuthValidator.validate(email: email) { throw issue }
        try await client.auth.resetPasswordForEmail(
            EmailAuthValidator.normalized(email), redirectTo: redirectTo)
    }

    /// Set a new password after a recovery link has signed the user in.
    public func updatePassword(_ password: String) async throws {
        if let issue = EmailAuthValidator.validate(newPassword: password) { throw issue }
        _ = try await client.auth.update(user: UserAttributes(password: password))
    }

    // MARK: - Account Lifecycle

    /// Sign out if Apple no longer authorizes this app. Returns false when it signed out.
    @discardableResult
    public func checkAppleCredentialState() async -> Bool {
        guard let accountID = user?.id, authProviderLabel == AuthProviderLabel.label(for: "apple"),
              let appleUserID = userDefaults.string(forKey: Keys.appleUserID(accountID)),
              let status = await credentialState(appleUserID),
              status.requiresSignOut, user?.id == accountID
        else { return true }
        userDefaults.removeObject(forKey: Keys.appleUserID(accountID))
        // The local session is removed even when the server request fails.
        try? await client.auth.signOut()
        continueAsGuest()
        return false
    }

    /// Delete the account through the `delete_user_account` database function, then remove this
    /// device's account data. Any other failure throws and keeps the session so the user can retry.
    public func deleteAccount() async throws -> AccountDeletionResult {
        guard let accountID = user?.id else { throw AuthServiceError.notSignedIn }
        var result = AccountDeletionResult.deleted
        do {
            try await client.rpc("delete_user_account").execute()
        } catch let error as PostgrestError where error.code == "PGRST202" {
            result = .deviceDataRemovedOnly
        }
        removeLocalData(for: accountID)
        try? await client.auth.signOut()
        continueAsGuest()
        return result
    }

    private func removeLocalData(for accountID: UUID) {
        if let appleUserID = userDefaults.string(forKey: Keys.appleUserID(accountID)) {
            userDefaults.removeObject(forKey: Keys.appleName(appleUserID))
        }
        userDefaults.removeObject(forKey: Keys.appleUserID(accountID))
        userDefaults.removeObject(forKey: TrainingSetupScope.account(accountID).storageKey)

        guard let storageRoot else { return }
        for path in ["BetterFit/Progress/\(accountID).json", "BetterFit/Pending/\(accountID)"] {
            try? FileManager.default.removeItem(at: storageRoot.appendingPathComponent(path))
        }
        try? WorkoutDraftStore(
            directory: storageRoot.appendingPathComponent("WorkoutDrafts"),
            scope: "normal:\(accountID.uuidString)"
        ).clear()
    }

    // MARK: - Session State

    private func setSignedIn(_ user: User) {
        let latestIdentity = user.identities?
            .max { ($0.lastSignInAt ?? .distantPast) < ($1.lastSignInAt ?? .distantPast) }
        let provider = latestIdentity?.provider ?? user.appMetadata["provider"]?.stringValue
        authProviderLabel = AuthProviderLabel.label(for: provider)

        let appleName = userDefaults.string(forKey: Keys.appleUserID(user.id))
            .flatMap { userDefaults.string(forKey: Keys.appleName($0)) }
        displayName = user.userMetadata["full_name"]?.stringValue
            ?? user.userMetadata["name"]?.stringValue
            ?? appleName
        // Published last so observers read matching label and name.
        self.user = AuthenticatedUser(user)
    }

    private enum Keys {
        static func appleUserID(_ accountID: UUID) -> String {
            "betterfit.auth.appleUserID.\(accountID.uuidString)"
        }
        static func appleName(_ appleUserID: String) -> String {
            "betterfit.auth.appleName.\(appleUserID)"
        }
    }

    private static var defaultStorageRoot: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    }

    private static func appleCredentialStatus(_ appleUserID: String) async -> AppleCredentialStatus? {
        #if canImport(AuthenticationServices)
        // An error means the state is unknown, which must not end the session.
        guard let state = try? await ASAuthorizationAppleIDProvider()
            .credentialState(forUserID: appleUserID) else { return nil }
        switch state {
        case .authorized: return .authorized
        case .revoked: return .revoked
        case .notFound: return .notFound
        case .transferred: return .transferred
        @unknown default: return nil
        }
        #else
        return nil
        #endif
    }

    // MARK: - Persistence

    /// Create a persistence service that uses the same session as this service.
    public func makePersistenceService() -> SupabasePersistenceService {
        SupabasePersistenceService(supabaseClient: client, accountID: user?.id)
    }
}

#if canImport(Combine)
extension AuthService: ObservableObject {}
#endif

extension AuthenticatedUser {
    init(_ user: User) {
        self.init(id: user.id, email: user.email)
    }
}

/// Supabase requires explicit session storage on platforms without its default store.
/// Tests also use it to stay out of the keychain.
final class InMemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]

    func store(key: String, value: Data) {
        lock.withLock { values[key] = value }
    }

    func retrieve(key: String) -> Data? {
        lock.withLock { values[key] }
    }

    func remove(key: String) {
        lock.withLock { values[key] = nil }
    }
}
