#if canImport(Combine)
import Combine
#endif
import Foundation
import Supabase

/// Manages account sessions and shares the authenticated client with cloud persistence.
@MainActor
public final class AuthService {
    private let client: SupabaseClient
    #if canImport(Combine)
    @Published public private(set) var user: AuthenticatedUser?
    #else
    public private(set) var user: AuthenticatedUser?
    #endif

    public var isAuthenticated: Bool { user != nil }
    public var isGuest: Bool { user == nil }

    public init(supabaseURL: URL, supabaseAnonKey: String) {
        #if os(Linux) || os(Android)
        client = SupabaseClient(
            supabaseURL: supabaseURL,
            supabaseKey: supabaseAnonKey,
            options: .init(auth: .init(storage: InMemoryAuthStorage()))
        )
        #else
        client = SupabaseClient(supabaseURL: supabaseURL, supabaseKey: supabaseAnonKey)
        #endif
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
            case .signedIn, .initialSession, .tokenRefreshed:
                user = session.map { AuthenticatedUser($0.user) }
            case .signedOut:
                continueAsGuest()
            default:
                break
            }
        }
    }

    public func continueAsGuest() {
        user = nil
    }

    public func signOut() async throws {
        try await client.auth.signOut()
        continueAsGuest()
    }

    // MARK: - Sign In

    public func signInWithApple(idToken: String, nonce: String) async throws {
        let session = try await client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)
        )
        setSignedIn(session.user)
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
        let session = try await client.auth.signIn(email: email, password: password)
        setSignedIn(session.user)
    }

    private func setSignedIn(_ user: User) {
        self.user = AuthenticatedUser(user)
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

#if os(Linux) || os(Android)
/// Supabase requires explicit session storage on platforms without its default store.
private final class InMemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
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
#endif
