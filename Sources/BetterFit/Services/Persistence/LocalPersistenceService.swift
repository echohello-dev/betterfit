import Foundation

/// Local persistence service using UserDefaults
/// Used for guest mode (unauthenticated users)
public final class LocalPersistenceService: PersistenceProtocol {
    private let userDefaults: UserDefaults
    private let lock = NSLock()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    // MARK: - Keys

    private enum Keys {
        static let workouts = "bf_workouts"
        static let templates = "bf_templates"
        static let plans = "bf_plans"
        static let activePlanId = "bf_active_plan_id"
        static let userProfile = "bf_user_profile"
        static let bodyMapRecovery = "bf_body_map_recovery"
        static let currentStreak = "bf_current_streak"
        static let longestStreak = "bf_longest_streak"
        static let lastWorkoutDate = "bf_last_workout_date"
    }

    // MARK: - Initialization

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    // MARK: - Workouts

    public func saveWorkout(_ workout: Workout) async throws {
        try saveWorkoutSynchronously(workout)
    }

    public func getWorkouts() async throws -> [Workout] {
        try getWorkoutsSynchronously()
    }

    public func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] {
        let allWorkouts = try getWorkoutsSynchronously()
        return allWorkouts.filter { workout in
            workout.date >= startDate && workout.date <= endDate
        }
    }

    public func deleteWorkout(_ workoutId: UUID) async throws {
        try withLock {
            try replaceWorkoutUnlocked(workoutId, with: nil)
        }
    }

    /// Synchronously persist a workout so relaunches immediately observe it.
    public func saveWorkoutSynchronously(_ workout: Workout) throws {
        try withLock {
            try replaceWorkoutUnlocked(workout.id, with: workout)
        }
    }

    /// Synchronously load persisted workouts, recovering valid entries if an older
    /// array contains an individual malformed record.
    public func getWorkoutsSynchronously() throws -> [Workout] {
        try withLock {
            try decodeWorkoutsUnlocked()
        }
    }

    /// Remove the stored record with `id`, then append `workout` if given. Records this
    /// version cannot decode are written back as they were, never dropped.
    private func replaceWorkoutUnlocked(_ id: UUID, with workout: Workout?) throws {
        let data = userDefaults.data(forKey: Keys.workouts) ?? Data("[]".utf8)

        if var workouts = try? decoder.decode([Workout].self, from: data) {
            workouts.removeAll { $0.id == id }
            if let workout { workouts.append(workout) }
            userDefaults.set(try encoder.encode(workouts), forKey: Keys.workouts)
            return
        }

        // Not a JSON array at all: throw and leave the stored bytes untouched.
        guard var records = try JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw CocoaError(.coderReadCorrupt)
        }
        records.removeAll { record in
            let storedId = (record as? [String: Any])?["id"] as? String
            return storedId.flatMap(UUID.init(uuidString:)) == id
        }
        if let workout {
            records.append(try JSONSerialization.jsonObject(with: encoder.encode(workout)))
        }
        userDefaults.set(
            try JSONSerialization.data(withJSONObject: records), forKey: Keys.workouts)
    }

    private func decodeWorkoutsUnlocked() throws -> [Workout] {
        guard let data = userDefaults.data(forKey: Keys.workouts) else {
            return []
        }
        do {
            return try decoder.decode([Workout].self, from: data)
        } catch let primaryError {
            // Preserve valid workouts if an older record in the array cannot be decoded.
            guard let rawArray = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
                throw primaryError
            }
            var recovered: [Workout] = []
            recovered.reserveCapacity(rawArray.count)
            for item in rawArray {
                guard JSONSerialization.isValidJSONObject(item),
                    let itemData = try? JSONSerialization.data(withJSONObject: item),
                    let workout = try? decoder.decode(Workout.self, from: itemData)
                else {
                    continue
                }
                recovered.append(workout)
            }
            if !recovered.isEmpty || rawArray.isEmpty {
                return recovered
            }
            throw primaryError
        }
    }

    // MARK: - Templates

    public func saveTemplate(_ template: WorkoutTemplate) async throws {
        var templates = try await getTemplates()
        templates.removeAll { $0.id == template.id }
        templates.append(template)
        let data = try encoder.encode(templates)
        userDefaults.set(data, forKey: Keys.templates)
    }

    public func getTemplates() async throws -> [WorkoutTemplate] {
        guard let data = userDefaults.data(forKey: Keys.templates) else {
            return []
        }
        return try decoder.decode([WorkoutTemplate].self, from: data)
    }

    public func deleteTemplate(_ templateId: UUID) async throws {
        var templates = try await getTemplates()
        templates.removeAll { $0.id == templateId }
        let data = try encoder.encode(templates)
        userDefaults.set(data, forKey: Keys.templates)
    }

    // MARK: - Training Plans

    public func savePlan(_ plan: TrainingPlan) async throws {
        var plans = try await getPlans()
        plans.removeAll { $0.id == plan.id }
        plans.append(plan)
        let data = try encoder.encode(plans)
        userDefaults.set(data, forKey: Keys.plans)
    }

    public func getActivePlan() async throws -> TrainingPlan? {
        guard let activePlanIdString = userDefaults.string(forKey: Keys.activePlanId),
            let activePlanId = UUID(uuidString: activePlanIdString)
        else {
            return nil
        }

        let plans = try await getPlans()
        return plans.first { $0.id == activePlanId }
    }

    public func getPlans() async throws -> [TrainingPlan] {
        guard let data = userDefaults.data(forKey: Keys.plans) else {
            return []
        }
        return try decoder.decode([TrainingPlan].self, from: data)
    }

    public func deletePlan(_ planId: UUID) async throws {
        var plans = try await getPlans()
        plans.removeAll { $0.id == planId }
        let data = try encoder.encode(plans)
        userDefaults.set(data, forKey: Keys.plans)

        // Clear active plan ID if this was the active plan
        if let activePlanIdString = userDefaults.string(forKey: Keys.activePlanId),
            let activePlanId = UUID(uuidString: activePlanIdString),
            activePlanId == planId
        {
            userDefaults.removeObject(forKey: Keys.activePlanId)
        }
    }

    // MARK: - User Profile

    public func saveUserProfile(_ profile: UserProfile) async throws {
        try saveUserProfileSynchronously(profile)
    }

    public func getUserProfile() async throws -> UserProfile? {
        try getUserProfileSynchronously()
    }

    public func saveUserProfileSynchronously(_ profile: UserProfile) throws {
        try withLock {
            let data = try encoder.encode(profile)
            userDefaults.set(data, forKey: Keys.userProfile)
        }
    }

    public func getUserProfileSynchronously() throws -> UserProfile? {
        try withLock {
            guard let data = userDefaults.data(forKey: Keys.userProfile) else {
                return nil
            }
            return try decoder.decode(UserProfile.self, from: data)
        }
    }

    // MARK: - Body Map Recovery

    public func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {
        try saveBodyMapRecoverySynchronously(recovery)
    }

    public func getBodyMapRecovery() async throws -> BodyMapRecovery? {
        try getBodyMapRecoverySynchronously()
    }

    public func saveBodyMapRecoverySynchronously(_ recovery: BodyMapRecovery) throws {
        try withLock {
            let data = try encoder.encode(recovery)
            userDefaults.set(data, forKey: Keys.bodyMapRecovery)
        }
    }

    public func getBodyMapRecoverySynchronously() throws -> BodyMapRecovery? {
        try withLock {
            guard let data = userDefaults.data(forKey: Keys.bodyMapRecovery) else {
                return nil
            }
            return try decoder.decode(BodyMapRecovery.self, from: data)
        }
    }

    // MARK: - Streaks

    public func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?)
        async throws
    {
        saveStreakDataSynchronously(
            currentStreak: currentStreak,
            longestStreak: longestStreak,
            lastWorkoutDate: lastWorkoutDate
        )
    }

    public func getStreakData() async throws -> (
        currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?
    ) {
        getStreakDataSynchronously()
    }

    public func saveStreakDataSynchronously(
        currentStreak: Int,
        longestStreak: Int,
        lastWorkoutDate: Date?
    ) {
        withLock {
            userDefaults.set(currentStreak, forKey: Keys.currentStreak)
            userDefaults.set(longestStreak, forKey: Keys.longestStreak)
            if let lastWorkoutDate {
                userDefaults.set(lastWorkoutDate, forKey: Keys.lastWorkoutDate)
            } else {
                userDefaults.removeObject(forKey: Keys.lastWorkoutDate)
            }
        }
    }

    public func getStreakDataSynchronously() -> (
        currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?
    ) {
        withLock {
            let currentStreak = userDefaults.integer(forKey: Keys.currentStreak)
            let longestStreak = userDefaults.integer(forKey: Keys.longestStreak)
            let lastWorkoutDate = userDefaults.object(forKey: Keys.lastWorkoutDate) as? Date
            return (currentStreak, longestStreak, lastWorkoutDate)
        }
    }

    // MARK: - Synchronous Plan & Template Reads

    public func getActivePlanSynchronously() throws -> TrainingPlan? {
        try withLock {
            guard let activePlanIdString = userDefaults.string(forKey: Keys.activePlanId),
                let activePlanId = UUID(uuidString: activePlanIdString)
            else {
                return nil
            }
            guard let data = userDefaults.data(forKey: Keys.plans) else {
                return nil
            }
            let plans = try decoder.decode([TrainingPlan].self, from: data)
            return plans.first { $0.id == activePlanId }
        }
    }

    public func getTemplatesSynchronously() throws -> [WorkoutTemplate] {
        try withLock {
            guard let data = userDefaults.data(forKey: Keys.templates) else {
                return []
            }
            return try decoder.decode([WorkoutTemplate].self, from: data)
        }
    }

    // MARK: - Migration

    public func clearAllData() async throws {
        withLock {
            userDefaults.removeObject(forKey: Keys.workouts)
            userDefaults.removeObject(forKey: Keys.templates)
            userDefaults.removeObject(forKey: Keys.plans)
            userDefaults.removeObject(forKey: Keys.activePlanId)
            userDefaults.removeObject(forKey: Keys.userProfile)
            userDefaults.removeObject(forKey: Keys.bodyMapRecovery)
            userDefaults.removeObject(forKey: Keys.currentStreak)
            userDefaults.removeObject(forKey: Keys.longestStreak)
            userDefaults.removeObject(forKey: Keys.lastWorkoutDate)
        }
    }

    private func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}
