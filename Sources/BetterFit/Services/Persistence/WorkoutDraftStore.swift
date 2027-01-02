import Foundation

/// Atomic, account-scoped checkpoints. Does not read or modify workout history.
public struct WorkoutDraftStore {
    /// Reject transient sign-in/sign-out states until storage matches its owner.
    public static func ownerScope(isGuest: Bool, userID: UUID?, usesLocalPersistence: Bool) -> String? {
        guard isGuest == usesLocalPersistence else { return nil }
        if isGuest { return "guest" }
        return userID?.uuidString
    }

    public enum StoreError: Error {
        case invalidCheckpoint
    }

    private struct Envelope: Codable {
        var version = 1
        let scope: String
        let draft: WorkoutDraft
    }

    private let directory: URL
    private let scope: String

    public init(directory: URL, scope: String) {
        self.directory = directory
        self.scope = scope
    }

    private var fileURL: URL {
        let name = Data(scope.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return directory.appendingPathComponent(name).appendingPathExtension("json")
    }

    public func save(_ draft: WorkoutDraft) throws {
        guard isValid(draft) else { throw StoreError.invalidCheckpoint }
        let data = try JSONEncoder().encode(Envelope(scope: scope, draft: draft))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: fileURL, options: .atomic)
        #endif
    }

    /// Completed IDs prevent replay after a process stops between saving history
    /// and removing its checkpoint. The caller remains responsible for history.
    public func load(completedWorkoutIDs: Set<UUID> = []) throws -> WorkoutDraft? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let envelope = try JSONDecoder().decode(Envelope.self, from: Data(contentsOf: fileURL))
        guard envelope.version == 1, envelope.scope == scope, isValid(envelope.draft) else {
            throw StoreError.invalidCheckpoint
        }
        if completedWorkoutIDs.contains(envelope.draft.workout.id) {
            try clear()
            return nil
        }
        return envelope.draft
    }

    public func clear() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    /// Local validation and durable completion evidence remain mandatory offline.
    public func loadForRestoration(
        localCompletedWorkoutIDs: () throws -> Set<UUID>,
        allowOfflineResume: Bool = false,
        fetchHistory: () async throws -> [Workout]
    ) async throws -> WorkoutDraft? {
        try Task.checkCancellation()
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        var completedIDs = try localCompletedWorkoutIDs()
        guard try load(completedWorkoutIDs: completedIDs) != nil else { return nil }
        do {
            let history = try await fetchHistory()
            completedIDs.formUnion(history.filter(\.isCompleted).map(\.id))
        } catch {
            try Task.checkCancellation()
            guard allowOfflineResume, Self.isConnectivityFailure(error) else { throw error }
        }
        try Task.checkCancellation()
        // Uploads and account changes may occur while the history request waits.
        completedIDs.formUnion(try localCompletedWorkoutIDs())
        return try load(completedWorkoutIDs: completedIDs)
    }

    private static func isConnectivityFailure(_ error: Error) -> Bool {
        guard let error = error as? URLError else { return false }
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut,
             .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
             .internationalRoamingOff, .dataNotAllowed:
            return true
        default:
            return false
        }
    }

    private func isValid(_ draft: WorkoutDraft) -> Bool {
        guard !draft.workout.isCompleted, draft.exerciseIndex >= 0, draft.setIndex >= 0 else { return false }
        return draft.workout.exercises.allSatisfy { exercise in
            exercise.sets.allSatisfy { set in
                guard set.reps > 0 else { return false }
                guard let weight = set.weight else { return true }
                return WeightUnitSetting.allCases.allSatisfy { unit in
                    let displayed = unit.convert(weight, from: .kg)
                    return displayed.isFinite && displayed >= 0 && displayed < Double(Int.max)
                }
            }
        }
    }
}
