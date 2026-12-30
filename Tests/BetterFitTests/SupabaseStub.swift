#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Foundation
import Supabase

/// In-memory stand-in for the PostgREST tables and auth endpoints, so the real Supabase
/// client can be exercised offline with synthetic data.
final class SupabaseStub: @unchecked Sendable {
    private let lock = NSLock()
    private var tables: [String: [[String: Any]]] = [:]
    private var legacySchema = false
    private var dropProfileReply = false
    private var recoveryWrites = 0
    var finishedWrites: Int { lock.withLock { recoveryWrites } }
    func loseProfileReply(_ enabled: Bool) { lock.withLock { dropProfileReply = enabled } }

    private var failingTables: Set<String> = []
    private var disconnectedTables: Set<String> = []
    private var heldTable: String?
    private let capturedRead = DispatchSemaphore(value: 0)
    private let releasedRead = DispatchSemaphore(value: 0)
    let host = "\(UUID().uuidString.lowercased()).invalid"

    init() { StubProtocol.register(self, host: host) }

    func useLegacySchema(_ enabled: Bool) { lock.withLock { legacySchema = enabled } }
    func fail(_ tables: String...) { lock.withLock { failingTables = Set(tables) } }
    func disconnect(_ tables: String...) { lock.withLock { disconnectedTables = Set(tables) } }
    fileprivate func isDisconnected(_ table: String) -> Bool { lock.withLock { disconnectedTables.contains(table) } }
    func holdNextRead(_ table: String) { lock.withLock { heldTable = table } }
    func waitForRead() -> Bool { capturedRead.wait(timeout: .now() + 5) == .success }
    func resumeHeldRead() { releasedRead.signal() }

    fileprivate func waitBeforeDelivery(_ request: URLRequest) {
        let held = lock.withLock {
            guard request.httpMethod == "GET", heldTable == request.url?.lastPathComponent else { return false }
            heldTable = nil
            return true
        }
        guard held else { return }
        capturedRead.signal()
        _ = releasedRead.wait(timeout: .now() + 5)
    }
    func recover() { lock.withLock { failingTables = [] } }
    func rows(_ table: String) -> [[String: Any]] { lock.withLock { tables[table] ?? [] } }
    func insert(_ row: [String: Any], into table: String) {
        lock.withLock { tables[table, default: []].append(row) }
    }

    /// A client signed in as `userID`.
    func client(userID: UUID) async throws -> SupabaseClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let client = SupabaseClient(
            supabaseURL: URL(string: "https://\(host)")!,
            supabaseKey: "synthetic",
            options: .init(
                auth: .init(storage: MemoryAuthStorage(), autoRefreshToken: false),
                global: .init(session: URLSession(configuration: configuration))))
        _ = try await client.auth.signIn(email: "\(userID.uuidString)@example.com", password: "x")
        return client
    }

    fileprivate func respond(to request: URLRequest, body: Data) -> (Int, Data) {
        let url = request.url!
        if url.path.hasPrefix("/auth/") { return (200, session(body: body)) }
        let table = url.lastPathComponent
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return lock.withLock {
            if failingTables.contains(table) { return (500, Data(#"{"message":"offline"}"#.utf8)) }
            let filters = query.compactMap { item -> (String, String)? in
                guard let value = item.value, value.hasPrefix("eq.") else { return nil }
                return (item.name, String(value.dropFirst(3)).lowercased())
            }
            func matches(_ row: [String: Any]) -> Bool {
                filters.allSatisfy { "\(row[$0.0] ?? "")".lowercased() == $0.1 }
            }
            switch request.httpMethod {
            case "POST":
                guard let json = try? JSONSerialization.jsonObject(with: body) else { return (400, Data()) }
                if table == "credit_workouts" { return creditWorkouts(json) }
                let incoming = (json as? [[String: Any]]) ?? [json as? [String: Any]].compactMap { $0 }
                let key = query.first { $0.name == "on_conflict" }?.value ?? "id"
                for var row in incoming {
                    if legacySchema, table == "workouts", row["tracks_sets"] != nil {
                        return (400, Data(#"{"code":"PGRST204","message":"Unknown column tracks_sets"}"#.utf8))
                    }
                    var stored = tables[table] ?? []
                    if table == "workouts" {
                        let existing = stored.first { $0["id"] as? String == row["id"] as? String }
                        row["profile_credited"] = existing?["profile_credited"] ?? false
                    }
                    stored.removeAll { "\($0[key] ?? "")" == "\(row[key] ?? "")" }
                    stored.append(row)
                    tables[table] = stored
                }
                if table == "body_map_recovery" { recoveryWrites += 1 }
                return (201, Data("[]".utf8))
            case "DELETE":
                tables[table]?.removeAll(where: matches)
                return (200, Data("[]".utf8))
            default:
                let found = (tables[table] ?? []).filter(matches)
                return (200, (try? JSONSerialization.data(withJSONObject: found)) ?? Data())
            }
        }
    }

    // Called under the table lock so a rejected batch cannot partially commit.
    private func creditWorkouts(_ json: Any) -> (Int, Data) {
        if failingTables.contains("user_profiles") { return (500, Data()) }
        guard let params = json as? [String: Any],
              let user = params["p_user_id"] as? String,
              let ids = params["p_workout_ids"] as? [String], !ids.isEmpty,
              let profileID = params["p_profile_id"] as? String,
              let username = params["p_username"] as? String,
              let current = params["p_current_streak"] as? Int,
              let longest = params["p_longest_streak"] as? Int else { return (400, Data()) }
        var workouts = tables["workouts"] ?? []
        let owned = workouts.indices.filter {
            workouts[$0]["user_id"] as? String == user && ids.contains(workouts[$0]["id"] as? String ?? "")
        }
        var profiles = tables["user_profiles"] ?? []
        if owned.isEmpty {
            let existing = profiles.first { $0["user_id"] as? String == user }
            return (200, Data(String(existing?["total_workouts"] as? Int ?? 0).utf8))
        }
        if !profiles.contains(where: { $0["user_id"] as? String == user }) {
            profiles.append(["id": profileID, "user_id": user, "username": username, "active_challenges": []])
        }
        guard let index = profiles.firstIndex(where: { $0["user_id"] as? String == user }) else {
            return (500, Data())
        }
        var total = profiles[index]["total_workouts"] as? Int ?? 0
        let pending = Set(params["p_pending_ids"] as? [String] ?? [])
        for workoutIndex in owned {
            let marker = workouts[workoutIndex]["profile_credited"]
            let id = workouts[workoutIndex]["id"] as? String ?? ""
            guard marker as? Bool == false || (marker is NSNull && pending.contains(id)) else { continue }
            workouts[workoutIndex]["profile_credited"] = true
            total += 1
        }
        profiles[index]["total_workouts"] = total
        profiles[index]["current_streak"] = current
        profiles[index]["longest_streak"] = max(longest, profiles[index]["longest_streak"] as? Int ?? 0)
        tables["workouts"] = workouts
        tables["user_profiles"] = profiles
        return dropProfileReply ? (503, Data()) : (200, Data(String(total).utf8))
    }

    private func session(body: Data) -> Data {
        let email = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["email"]
        let id = String((email as? String ?? "").prefix(36))
        let session: [String: Any] = [
            "access_token": "a.b.c", "token_type": "bearer", "expires_in": 3600,
            "expires_at": Date().timeIntervalSince1970 + 3600, "refresh_token": "r",
            "user": [
                "id": id, "aud": "authenticated",
                "app_metadata": [String: String](), "user_metadata": [String: String](),
                "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z",
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: session)) ?? Data()
    }
}

private final class MemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    func store(key: String, value: Data) { lock.withLock { values[key] = value } }
    func retrieve(key: String) -> Data? { lock.withLock { values[key] } }
    func remove(key: String) { lock.withLock { values[key] = nil } }
}

private final class StubProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var stubs: [String: SupabaseStub] = [:]

    static func register(_ stub: SupabaseStub, host: String) {
        lock.withLock { stubs[host] = stub }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var body = request.httpBody ?? Data()
        if body.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 65536)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
                body.append(buffer, count: count)
            }
            stream.close()
        }
        let url = request.url!
        let stub = Self.lock.withLock { Self.stubs[url.host!] }!
        if stub.isDisconnected(url.lastPathComponent == "credit_workouts" ? "user_profiles" : url.lastPathComponent) {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let (status, data) = stub.respond(to: request, body: body)
        stub.waitBeforeDelivery(request)
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
