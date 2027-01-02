import Foundation
import PostgREST
import Supabase

/// Supabase persistence service using PostgreSQL
/// Used for authenticated users (cloud sync)
public final class SupabasePersistenceService: PersistenceProtocol, WorkoutProgressOwner {
    var progressAccountID: UUID? { accountID }
    let progressRoot: URL?
    private let client: SupabaseClient
    private let accountID: UUID?
    private let pendingDirectory: URL?
    private static let fileLock = NSLock()
    private let decoder = SupabasePersistenceService.makeDecoder()

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = PostgrestClient.Configuration.jsonDecoder.dateDecodingStrategy
        return decoder
    }

    // MARK: - Table Names

    private enum Tables {
        static let workouts = "workouts"
        static let templates = "workout_templates"
        static let plans = "training_plans"
        static let userProfiles = "user_profiles"
        static let bodyMapRecovery = "body_map_recovery"
        static let streaks = "streak_data"
    }

    // MARK: - Initialization

    public init(supabaseClient: SupabaseClient, accountID: UUID? = nil,
                storageRoot: URL? = nil) {
        self.accountID = accountID ?? supabaseClient.auth.currentUser?.id
        let root = storageRoot ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        progressRoot = root
        pendingDirectory = self.accountID.flatMap { id in
            root?.appendingPathComponent("BetterFit/Pending/\(id)")
        }
        self.client = supabaseClient
    }

    // MARK: - Helpers

    /// Gets the current authenticated user's ID
    private func getCurrentUserId() throws -> UUID {
        guard let user = client.auth.currentUser, user.id == accountID else {
            throw PersistenceError.notAuthenticated
        }
        return user.id
    }

    /// Error types for persistence operations
    public enum PersistenceError: Error, LocalizedError {
        case notAuthenticated

        public var errorDescription: String? {
            switch self {
            case .notAuthenticated:
                return "User must be authenticated to perform this operation"
            }
        }
    }

    // MARK: - Workouts

    /// Wrapper to include user_id when saving workouts
    struct WorkoutRecord: Encodable {
        let id: UUID
        let userId: UUID
        let name: String
        let exercises: [WorkoutExercise]
        let date: Date
        let duration: TimeInterval?
        let isCompleted: Bool
        let templateId: UUID?
        let tracksSets: Bool?

        init(_ workout: Workout, userId: UUID) {
            id = workout.id
            self.userId = userId
            name = workout.name
            exercises = workout.exercises
            date = workout.date
            duration = workout.duration
            isCompleted = workout.isCompleted
            templateId = workout.templateId
            tracksSets = workout.tracksSets
        }

        enum CodingKeys: String, CodingKey {
            case id
            case userId = "user_id"
            case name
            case exercises
            case date
            case duration
            case isCompleted = "is_completed"
            case templateId = "template_id"
            case tracksSets = "tracks_sets"
        }
    }

    public func saveWorkout(_ workout: Workout) async throws {
        try stage(workout)
        try await upload(workout)
    }

    func upload(_ workout: Workout) async throws {
        let userId = try getCurrentUserId()
        // Leave the staged file intact if either local handoff write failed.
        if let file = pendingDirectory?.appendingPathComponent(workout.id.uuidString) {
            try Self.fileLock.withLock {
                guard FileManager.default.fileExists(atPath: file.path) else { return }
                if try readPending(file).firstCredit == true { throw CocoaError(.fileWriteUnknown) }
            }
        }
        let record = WorkoutRecord(workout, userId: userId)
        try await client
            .from(Tables.workouts)
            .upsert(record)
            .execute()
        if let file = pendingDirectory?.appendingPathComponent(workout.id.uuidString) {
            try Self.fileLock.withLock {
                guard FileManager.default.fileExists(atPath: file.path) else { return }
                let stored = try readPending(file)
                guard stored.workout == workout, stored.firstCredit != true else { return }
                if workout.isCompleted, let scope = stored.draftScope, let marker = markerURL(scope) {
                    // Pending data protects the handoff until this tiny marker is
                    // durable. No uploaded workout payload is retained.
                    try JSONEncoder().encode(workout.id).write(to: marker, options: .atomic)
                }
                try FileManager.default.removeItem(at: file)
            }
        }
    }

    private struct HistoryRow: Decodable {
        let workout: Workout?

        init(from decoder: Decoder) {
            workout = try? Workout(from: decoder)
        }
    }

    static func decodeWorkouts(_ data: Data) throws -> [Workout] {
        return try makeDecoder().decode([HistoryRow].self, from: data).compactMap(\.workout)
    }

    public func getWorkouts() async throws -> [Workout] {
        let data = try await client
            .from(Tables.workouts)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .order("date", ascending: false)
            .execute()
            .data
        return try Self.decodeWorkouts(data)
    }

    public func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] {
        let startStr = ISO8601DateFormatter().string(from: startDate)
        let endStr = ISO8601DateFormatter().string(from: endDate)

        let data = try await client
            .from(Tables.workouts)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .gte("date", value: startStr)
            .lte("date", value: endStr)
            .order("date", ascending: false)
            .execute()
            .data
        return try Self.decodeWorkouts(data)
    }

    public func deleteWorkout(_ workoutId: UUID) async throws {
        try await client
            .from(Tables.workouts)
            .delete()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .eq("id", value: workoutId.uuidString)
            .execute()
        if let file = pendingDirectory?.appendingPathComponent(workoutId.uuidString),
           FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }

    // MARK: - Templates

    /// Wrapper to include user_id when saving templates
    private struct TemplateRecord: Encodable {
        let id: UUID
        let userId: UUID
        let name: String
        let description: String?
        let exercises: [TemplateExercise]
        let tags: [String]
        let createdDate: Date
        let lastUsedDate: Date?

        enum CodingKeys: String, CodingKey {
            case id
            case userId = "user_id"
            case name
            case description
            case exercises
            case tags
            case createdDate = "created_date"
            case lastUsedDate = "last_used_date"
        }
    }

    public func saveTemplate(_ template: WorkoutTemplate) async throws {
        let userId = try getCurrentUserId()
        let record = TemplateRecord(
            id: template.id,
            userId: userId,
            name: template.name,
            description: template.description,
            exercises: template.exercises,
            tags: template.tags,
            createdDate: template.createdDate,
            lastUsedDate: template.lastUsedDate
        )
        try await client
            .from(Tables.templates)
            .upsert(record)
            .execute()
    }

    public func getTemplates() async throws -> [WorkoutTemplate] {
        let data = try await client
            .from(Tables.templates)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .execute()
            .data
        let response = try decoder.decode([WorkoutTemplate].self, from: data)
        return response
    }

    public func deleteTemplate(_ templateId: UUID) async throws {
        try await client
            .from(Tables.templates)
            .delete()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .eq("id", value: templateId.uuidString)
            .execute()
    }

    // MARK: - Training Plans

    /// Wrapper to include user_id when saving plans
    private struct PlanRecord: Encodable {
        let id: UUID
        let userId: UUID
        let name: String
        let description: String?
        let weeks: [TrainingWeek]
        let currentWeek: Int
        let goal: TrainingGoal
        let createdDate: Date
        let aiAdapted: Bool

        enum CodingKeys: String, CodingKey {
            case id
            case userId = "user_id"
            case name
            case description
            case weeks
            case currentWeek = "current_week"
            case goal
            case createdDate = "created_date"
            case aiAdapted = "ai_adapted"
        }
    }

    public func savePlan(_ plan: TrainingPlan) async throws {
        let userId = try getCurrentUserId()
        let record = PlanRecord(
            id: plan.id,
            userId: userId,
            name: plan.name,
            description: plan.description,
            weeks: plan.weeks,
            currentWeek: plan.currentWeek,
            goal: plan.goal,
            createdDate: plan.createdDate,
            aiAdapted: plan.aiAdapted
        )
        try await client
            .from(Tables.plans)
            .upsert(record)
            .execute()
    }

    public func getActivePlan() async throws -> TrainingPlan? {
        let data = try await client
            .from(Tables.plans)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .limit(1)
            .execute()
            .data
        let response = try decoder.decode([TrainingPlan].self, from: data)
        return response.first
    }

    public func getPlans() async throws -> [TrainingPlan] {
        let data = try await client
            .from(Tables.plans)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .execute()
            .data
        let response = try decoder.decode([TrainingPlan].self, from: data)
        return response
    }

    public func deletePlan(_ planId: UUID) async throws {
        try await client
            .from(Tables.plans)
            .delete()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .eq("id", value: planId.uuidString)
            .execute()
    }

    // MARK: - User Profile

    /// Wrapper to include user_id when saving profiles
    private struct ProfileRecord: Encodable {
        let id: UUID
        let userId: UUID
        let username: String
        let currentStreak: Int
        let longestStreak: Int
        let totalWorkouts: Int
        let activeChallenges: [UUID]

        enum CodingKeys: String, CodingKey {
            case id
            case userId = "user_id"
            case username
            case currentStreak = "current_streak"
            case longestStreak = "longest_streak"
            case totalWorkouts = "total_workouts"
            case activeChallenges = "active_challenges"
        }
    }

    public func saveUserProfile(_ profile: UserProfile) async throws {
        let userId = try getCurrentUserId()
        let record = ProfileRecord(
            id: profile.id,
            userId: userId,
            username: profile.username == "User" ? "User-\(profile.id)" : profile.username,
            currentStreak: profile.currentStreak,
            longestStreak: profile.longestStreak,
            totalWorkouts: profile.totalWorkouts,
            activeChallenges: profile.activeChallenges
        )
        try await client
            .from(Tables.userProfiles)
            .upsert(record, onConflict: "user_id")
            .execute()
    }

    public func getUserProfile() async throws -> UserProfile? {
        let data = try await client
            .from(Tables.userProfiles)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .limit(1)
            .execute()
            .data
        let response = try decoder.decode([UserProfile].self, from: data)
        return response.first.map { profile in
            var display = profile
            if display.username == "User-\(profile.id)" { display.username = "User" }
            return display
        }
    }
}

// MARK: - Body Map Recovery

extension SupabasePersistenceService {
    /// Wrapper to include user_id when saving recovery data
    private struct RecoveryRecord: Encodable {
        let userId: UUID
        let regions: [BodyRegion: RecoveryStatus]
        let lastUpdated: Date

        enum CodingKeys: String, CodingKey {
            case userId = "user_id"
            case regions
            case lastUpdated = "last_updated"
        }
    }

    public func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {
        let userId = try getCurrentUserId()
        let record = RecoveryRecord(
            userId: userId,
            regions: recovery.regions,
            lastUpdated: recovery.lastUpdated
        )
        try await client
            .from(Tables.bodyMapRecovery)
            .upsert(record, onConflict: "user_id")
            .execute()
    }

    public func getBodyMapRecovery() async throws -> BodyMapRecovery? {
        let data = try await client
            .from(Tables.bodyMapRecovery)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .limit(1)
            .execute()
            .data
        let response = try decoder.decode([BodyMapRecovery].self, from: data)
        return response.first
    }

}

// MARK: - Streaks

extension SupabasePersistenceService {

    public func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?)
        async throws
    {
        let userId = try getCurrentUserId()

        struct StreakDataRequest: Encodable {
            let userId: UUID
            let currentStreak: Int
            let longestStreak: Int
            let lastWorkoutDate: Date?

            enum CodingKeys: String, CodingKey {
                case userId = "user_id"
                case currentStreak = "current_streak"
                case longestStreak = "longest_streak"
                case lastWorkoutDate = "last_workout_date"
            }
        }

        let streakData = StreakDataRequest(
            userId: userId,
            currentStreak: currentStreak,
            longestStreak: longestStreak,
            lastWorkoutDate: lastWorkoutDate
        )

        try await client
            .from(Tables.streaks)
            .upsert(streakData, onConflict: "user_id")
            .execute()
    }

    public func getStreakData() async throws -> (
        currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?
    ) {
        struct StreakResponse: Decodable {
            let currentStreak: Int
            let longestStreak: Int
            let lastWorkoutDate: Date?

            enum CodingKeys: String, CodingKey {
                case currentStreak = "current_streak"
                case longestStreak = "longest_streak"
                case lastWorkoutDate = "last_workout_date"
            }
        }

        let response: [StreakResponse] =
            try await client
            .from(Tables.streaks)
            .select()
            .eq("user_id", value: try getCurrentUserId().uuidString)
            .limit(1)
            .execute()
            .value

        guard let streakResponse = response.first else {
            return (0, 0, nil)
        }

        return (
            streakResponse.currentStreak,
            streakResponse.longestStreak,
            streakResponse.lastWorkoutDate
        )
    }

    // MARK: - Migration

    public func clearAllData() async throws {
        let user = try getCurrentUserId()
        if let pendingDirectory, FileManager.default.fileExists(atPath: pendingDirectory.path) {
            try FileManager.default.removeItem(at: pendingDirectory)
        }
        if let progressFile, FileManager.default.fileExists(atPath: progressFile.path) {
            try FileManager.default.removeItem(at: progressFile)
        }
        for table in [Tables.workouts, Tables.templates, Tables.plans, Tables.userProfiles,
                      Tables.bodyMapRecovery, Tables.streaks] {
            try await client.from(table).delete().eq("user_id", value: user.uuidString).execute()
        }
    }
}

// MARK: - Pending uploads

extension SupabasePersistenceService {
    /// Validate durable local evidence before allowing an offline draft resume.
    public func locallyCompletedWorkoutIDs(for userID: UUID, draftScope: String) throws -> Set<UUID> {
        guard try getCurrentUserId() == userID else { throw PersistenceError.notAuthenticated }
        return try Self.fileLock.withLock {
            var ids = Set(try pendingFiles().map { try readPending($0).workout }.filter(\.isCompleted).map(\.id))
            if let marker = markerURL(draftScope), FileManager.default.fileExists(atPath: marker.path) {
                ids.insert(try JSONDecoder().decode(UUID.self, from: Data(contentsOf: marker)))
            }
            return ids
        }
    }

    /// Call only after this scope's checkpoint has been removed (or is absent).
    public func acknowledgeWorkoutDraftCleared(for userID: UUID, draftScope: String) throws {
        guard try getCurrentUserId() == userID else { throw PersistenceError.notAuthenticated }
        try Self.fileLock.withLock {
            for file in try pendingFiles() {
                // Cleanup must leave unreadable uploads intact for recovery.
                guard var stored = try? readPending(file), stored.draftScope == draftScope else { continue }
                stored.draftScope = nil
                try JSONEncoder().encode(stored).write(to: file, options: .atomic)
            }
            if let marker = markerURL(draftScope), FileManager.default.fileExists(atPath: marker.path) {
                try FileManager.default.removeItem(at: marker)
            }
        }
    }

    struct PendingWorkout: Codable {
        let workout: Workout
        var draftScope: String?
        var firstCredit: Bool?
    }

    private func markerURL(_ scope: String) -> URL? {
        let key = Data(scope.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
        return pendingDirectory?.appendingPathComponent(".completed-draft-\(key)")
    }

    private func pendingFiles() throws -> [URL] {
        guard let pendingDirectory, FileManager.default.fileExists(atPath: pendingDirectory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: pendingDirectory, includingPropertiesForKeys: nil)
            .filter { !$0.lastPathComponent.hasPrefix(".completed-draft-") }
    }

    private func readPending(_ file: URL) throws -> PendingWorkout {
        let data = try Data(contentsOf: file)
        let stored: PendingWorkout
        if let envelope = try? JSONDecoder().decode(PendingWorkout.self, from: data) {
            stored = envelope
        } else {
            stored = PendingWorkout(workout: try JSONDecoder().decode(Workout.self, from: data), draftScope: nil)
        }
        guard file.lastPathComponent == stored.workout.id.uuidString else { throw CocoaError(.fileReadCorruptFile) }
        return stored
    }

    // Write before dismissing the active session, even if the process exits before upload.
    func stage(_ workout: Workout, workoutDraftScope: String? = nil, firstCredit: Bool = false) throws {
        _ = try getCurrentUserId()
        guard let pendingDirectory else { throw CocoaError(.fileNoSuchFile) }
        try Self.fileLock.withLock {
            try FileManager.default.createDirectory(at: pendingDirectory, withIntermediateDirectories: true)
            let file = pendingDirectory.appendingPathComponent(workout.id.uuidString)
            // A save-only edit can arrive before the first completion reaches the journal.
            let outstanding = try FileManager.default.fileExists(atPath: file.path) && readPending(file).firstCredit == true
            let intent = outstanding || (firstCredit && workout.earnsTrainingCredit)
            let stored = PendingWorkout(workout: workout, draftScope: workoutDraftScope, firstCredit: intent)
            try JSONEncoder().encode(stored).write(to: file, options: .atomic)
        }
    }

    func markCreditJournalled(_ id: UUID) throws {
        guard let file = pendingDirectory?.appendingPathComponent(id.uuidString) else { return }
        try Self.fileLock.withLock {
            var stored = try readPending(file)
            guard stored.firstCredit == true else { return }
            stored.firstCredit = false
            try JSONEncoder().encode(stored).write(to: file, options: .atomic)
        }
    }

    func pendingWorkouts() -> [Workout] {
        pendingCompletions().map(\.workout)
    }

    func pendingCompletions() -> [PendingWorkout] {
        guard pendingDirectory != nil, (try? getCurrentUserId()) != nil else { return [] }
        return Self.fileLock.withLock {
            return ((try? pendingFiles()) ?? []).compactMap { try? readPending($0) }
        }
    }
}

// MARK: - Workout credit

extension SupabasePersistenceService {
    func creditWorkouts(_ ids: Set<UUID>, pending: Set<UUID>, profile: UserProfile) async throws -> Int {
        struct Credit: Encodable, Sendable {
            let user: UUID
            let workouts: [UUID]
            let pending: [UUID]
            let profileID: UUID
            let username: String
            let current: Int
            let longest: Int

            enum CodingKeys: String, CodingKey {
                case user = "p_user_id"
                case workouts = "p_workout_ids"
                case pending = "p_pending_ids"
                case profileID = "p_profile_id"
                case username = "p_username"
                case current = "p_current_streak"
                case longest = "p_longest_streak"
            }
        }

        let credit = Credit(
            user: try getCurrentUserId(), workouts: Array(ids), pending: Array(pending),
            profileID: profile.id,
            username: profile.username == "User" ? "User-\(profile.id)" : profile.username,
            current: profile.currentStreak, longest: profile.longestStreak
        )
        return try await client.rpc("credit_workouts", params: credit).execute().value
    }
}
