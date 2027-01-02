import Foundation
import XCTest

@testable import BetterFit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Pure helpers

final class AuthHelperTests: XCTestCase {
    func testNonceHasRequestedLengthAllowedCharactersAndIsRandom() {
        let allowed = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        let first = AppleSignInNonce.random()
        XCTAssertEqual(first.count, 32)
        XCTAssertTrue(first.allSatisfy { allowed.contains($0) })
        XCTAssertNotEqual(first, AppleSignInNonce.random())
        XCTAssertEqual(AppleSignInNonce.random(length: 7).count, 7)
    }

    #if canImport(CryptoKit)
    func testNonceSHA256IsLowercaseHex() {
        XCTAssertEqual(
            AppleSignInNonce.sha256("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }
    #endif

    func testEmailValidation() {
        XCTAssertNil(EmailAuthValidator.validate(email: " a@b.co "))
        for email in ["", "plain", "a@", "@b.co", "a@b", "a b@c.co", "a@@b.co", "a@b."] {
            XCTAssertEqual(EmailAuthValidator.validate(email: email), .invalidEmail, email)
        }
    }

    func testPasswordValidationOnlyEnforcesLengthWhenCreatingPassword() {
        XCTAssertEqual(
            EmailAuthValidator.validate(email: "a@b.co", password: "", isSignUp: false), .missingPassword)
        XCTAssertNil(EmailAuthValidator.validate(email: "a@b.co", password: "123", isSignUp: false))
        XCTAssertEqual(
            EmailAuthValidator.validate(email: "a@b.co", password: "12345", isSignUp: true), .shortPassword)
        XCTAssertNil(EmailAuthValidator.validate(email: "a@b.co", password: "123456", isSignUp: true))
    }

    func testAppleDisplayNameFormatting() {
        var name = PersonNameComponents()
        XCTAssertNil(AppleDisplayNameFormatter.string(from: nil))
        XCTAssertNil(AppleDisplayNameFormatter.string(from: name))
        name.givenName = "Ada"
        name.familyName = "Lovelace"
        XCTAssertEqual(AppleDisplayNameFormatter.string(from: name), "Ada Lovelace")
    }

    func testOnlyRevokedOrMissingAppleCredentialsRequireSignOut() {
        XCTAssertTrue(AppleCredentialStatus.revoked.requiresSignOut)
        XCTAssertTrue(AppleCredentialStatus.notFound.requiresSignOut)
        XCTAssertFalse(AppleCredentialStatus.authorized.requiresSignOut)
        XCTAssertFalse(AppleCredentialStatus.transferred.requiresSignOut)
    }

    func testProviderLabels() {
        XCTAssertEqual(AuthProviderLabel.label(for: "apple"), "Apple")
        XCTAssertEqual(AuthProviderLabel.label(for: "google"), "Google")
        XCTAssertEqual(AuthProviderLabel.label(for: "email"), "Email")
        XCTAssertEqual(AuthProviderLabel.label(for: nil), "Account")
    }
}

// MARK: - AuthService against a stubbed Supabase

@MainActor
final class AuthServiceTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var root: URL!
    private var credentialStatus: AppleCredentialStatus?

    override func setUp() async throws {
        StubURLProtocol.reset()
        suiteName = "AuthServiceTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        root = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName)
        credentialStatus = .authorized
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    private func makeService() -> AuthService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return AuthService(
            supabaseURL: URL(string: "https://stub.supabase.co")!,
            supabaseAnonKey: "anon",
            session: URLSession(configuration: configuration),
            storage: InMemoryAuthStorage(),
            userDefaults: defaults,
            storageRoot: root,
            credentialState: { [weak self] _ in await self?.credentialStatus }
        )
    }

    private func signInWithApple(
        _ service: AuthService, name: PersonNameComponents? = nil, appleUserID: String = "apple-1"
    ) async throws {
        StubURLProtocol.stub("/auth/v1/token", body: Self.session(provider: "apple"))
        try await service.signInWithApple(
            idToken: "token", nonce: "nonce", fullName: name, appleUserID: appleUserID)
    }

    // MARK: - Sign up and reset

    func testSignUpPostsToSignUpEndpointNotPasswordSignIn() async throws {
        StubURLProtocol.stub("/auth/v1/signup", body: Self.user(provider: "email"))
        let service = makeService()
        try await service.signUpWithEmail(email: " new@example.com ", password: "secret1")

        XCTAssertEqual(StubURLProtocol.paths, ["/auth/v1/signup"])
        XCTAssertEqual(StubURLProtocol.bodies.first?["email"] as? String, "new@example.com")
        XCTAssertFalse(service.isAuthenticated, "Unconfirmed accounts have no session")
    }

    func testSignUpWithSessionSignsIn() async throws {
        StubURLProtocol.stub("/auth/v1/signup", body: Self.session(provider: "email"))
        let service = makeService()
        try await service.signUpWithEmail(email: "new@example.com", password: "secret1")

        XCTAssertTrue(service.isAuthenticated)
        XCTAssertEqual(service.authProviderLabel, "Email")
    }

    func testInvalidSignUpNeverReachesServer() async {
        let service = makeService()
        do {
            try await service.signUpWithEmail(email: "nope", password: "secret1")
            XCTFail("Expected validation error")
        } catch {
            XCTAssertEqual(error as? EmailAuthValidator.Issue, .invalidEmail)
        }
        XCTAssertTrue(StubURLProtocol.paths.isEmpty)
    }

    func testResetPasswordRequestsRecoveryEmail() async throws {
        StubURLProtocol.stub("/auth/v1/recover", body: [:])
        try await makeService().resetPassword(
            email: "me@example.com", redirectTo: URL(string: "betterfit://auth/reset"))

        XCTAssertEqual(StubURLProtocol.paths, ["/auth/v1/recover"])
        XCTAssertTrue(StubURLProtocol.queries.first?.contains("betterfit") == true)
    }

    func testUpdatePasswordValidatesThenUpdatesUser() async throws {
        let service = makeService()
        try await signInWithApple(service)
        StubURLProtocol.stub("/auth/v1/user", body: Self.user(provider: "email"))

        do {
            try await service.updatePassword("123")
            XCTFail("Expected validation error")
        } catch {
            XCTAssertEqual(error as? EmailAuthValidator.Issue, .shortPassword)
        }
        try await service.updatePassword("123456")

        XCTAssertEqual(StubURLProtocol.bodies.last?["password"] as? String, "123456")
    }

    // MARK: - Apple sign in

    func testAppleSignInExposesProviderAndPersistsFirstName() async throws {
        var name = PersonNameComponents()
        name.givenName = "Ada"
        name.familyName = "Lovelace"
        StubURLProtocol.stub("/auth/v1/user", body: Self.user(provider: "apple", name: "Ada Lovelace"))
        let service = makeService()
        XCTAssertEqual(service.authProviderLabel, "Guest")

        try await signInWithApple(service, name: name)

        XCTAssertEqual(service.authProviderLabel, "Apple")
        XCTAssertEqual(service.displayName, "Ada Lovelace")
        XCTAssertTrue(StubURLProtocol.paths.contains("/auth/v1/user"), "Name is pushed to metadata")

        // Apple omits the name on every later authorization.
        let relaunched = makeService()
        try await signInWithApple(relaunched)
        XCTAssertEqual(relaunched.displayName, "Ada Lovelace")
    }

    func testNameSurvivesFailedFirstSignIn() async throws {
        var name = PersonNameComponents()
        name.givenName = "Ada"
        let service = makeService()
        StubURLProtocol.stub("/auth/v1/token", status: 400, body: ["msg": "down"])
        do {
            try await service.signInWithApple(
                idToken: "token", nonce: "nonce", fullName: name, appleUserID: "apple-1")
            XCTFail("Expected failure")
        } catch {}
        try await signInWithApple(service)
        XCTAssertEqual(service.displayName, "Ada")
    }

    // MARK: - Credential state

    func testRevokedAppleCredentialSignsOut() async throws {
        let service = makeService()
        try await signInWithApple(service)
        credentialStatus = .revoked
        let isValid = await service.checkAppleCredentialState()

        XCTAssertFalse(isValid)
        XCTAssertTrue(service.isGuest)
        XCTAssertEqual(service.authProviderLabel, "Guest")
    }

    func testAuthorizedOrUnknownCredentialStaysSignedIn() async throws {
        let service = makeService()
        try await signInWithApple(service)
        for status in [AppleCredentialStatus.authorized, nil] {
            credentialStatus = status
            let isValid = await service.checkAppleCredentialState()
            XCTAssertTrue(isValid)
            XCTAssertTrue(service.isAuthenticated)
        }
    }

    func testEmailAccountIgnoresAppleCredentialState() async throws {
        let service = makeService()
        StubURLProtocol.stub("/auth/v1/token", body: Self.session(provider: "email"))
        try await service.signInWithEmail(email: "me@example.com", password: "secret1")
        credentialStatus = .revoked
        let isValid = await service.checkAppleCredentialState()

        XCTAssertTrue(isValid)
        XCTAssertTrue(service.isAuthenticated)
    }

    // MARK: - Account deletion

    private func seedLocalAccountData() throws -> [URL] {
        let id = Self.userID
        defaults.set(Data(), forKey: TrainingSetupScope.account(id).storageKey)
        defaults.set(Data(), forKey: TrainingSetupScope.guest.storageKey)
        let files = [
            root.appendingPathComponent("BetterFit/Progress/\(id).json"),
            root.appendingPathComponent("BetterFit/Pending/\(id)/workout.json")
        ]
        for file in files {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: file)
        }
        return files
    }

    func testDeleteAccountRemovesServerAccountAndLocalAccountData() async throws {
        let service = makeService()
        try await signInWithApple(service)
        let files = try seedLocalAccountData()
        StubURLProtocol.stub("/rest/v1/rpc/delete_user_account", body: [:])
        let result = try await service.deleteAccount()

        XCTAssertEqual(result, .deleted)
        XCTAssertTrue(service.isGuest)
        XCTAssertTrue(files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        XCTAssertNil(defaults.data(forKey: TrainingSetupScope.account(Self.userID).storageKey))
        XCTAssertNotNil(defaults.data(forKey: TrainingSetupScope.guest.storageKey), "Guest data stays")
        XCTAssertFalse(
            defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("betterfit.auth.") })
    }

    func testMissingDeleteFunctionSignsOutAndReportsServerAccountRemains() async throws {
        let service = makeService()
        try await signInWithApple(service)
        StubURLProtocol.stub(
            "/rest/v1/rpc/delete_user_account", status: 404,
            body: ["code": "PGRST202", "message": "Could not find the function"])
        let result = try await service.deleteAccount()

        XCTAssertEqual(result, .deviceDataRemovedOnly)
        XCTAssertTrue(service.isGuest)
    }

    func testFailedDeletionKeepsSessionAndData() async throws {
        let service = makeService()
        try await signInWithApple(service)
        let files = try seedLocalAccountData()
        StubURLProtocol.stub(
            "/rest/v1/rpc/delete_user_account", status: 500,
            body: ["code": "XX000", "message": "boom"])

        do {
            _ = try await service.deleteAccount()
            XCTFail("Expected failure")
        } catch {}

        XCTAssertTrue(service.isAuthenticated)
        XCTAssertTrue(files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    }

    func testGuestCannotDeleteAccount() async {
        do {
            _ = try await makeService().deleteAccount()
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? AuthServiceError, .notSignedIn)
        }
    }

    // MARK: - Fixtures

    private static let userID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

    private static func user(provider: String, name: String? = nil) -> [String: Any] {
        [
            "id": userID.uuidString,
            "aud": "authenticated",
            "email": "me@example.com",
            "app_metadata": ["provider": provider],
            "user_metadata": name.map { ["full_name": $0] } ?? [:],
            "created_at": "2026-01-01T00:00:00Z",
            "updated_at": "2026-01-01T00:00:00Z"
        ]
    }

    private static func session(provider: String) -> [String: Any] {
        [
            "access_token": "access",
            "token_type": "bearer",
            "expires_in": 3600,
            "expires_at": Date().timeIntervalSince1970 + 3600,
            "refresh_token": "refresh",
            "user": user(provider: provider)
        ]
    }
}

// MARK: - HTTP stub

private final class StubURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var stubs: [String: (Int, Data)] = [:]
    nonisolated(unsafe) private static var requests: [(URL, [String: Any])] = []

    static var paths: [String] { lock.withLock { requests.map { $0.0.path } } }
    static var queries: [String] { lock.withLock { requests.map { $0.0.query ?? "" } } }
    static var bodies: [[String: Any]] { lock.withLock { requests.map { $0.1 } } }

    static func reset() {
        lock.withLock {
            stubs = [:]
            requests = []
        }
    }

    static func stub(_ path: String, status: Int = 200, body: [String: Any]) {
        let data = (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
        lock.withLock { stubs[path] = (status, data) }
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let body = (try? JSONSerialization.jsonObject(with: Self.data(of: request))) as? [String: Any]
        let stub = Self.lock.withLock {
            Self.requests.append((url, body ?? [:]))
            return Self.stubs[url.path]
        }
        let (status, data) = stub ?? (404, Data("{}".utf8))
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func data(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
