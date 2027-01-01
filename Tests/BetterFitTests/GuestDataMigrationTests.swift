import BetterFit
import Foundation
import Testing

@Suite("Standalone guest migration")
@MainActor
struct GuestDataMigrationTests {
    @Test("Guest to A to B excludes the onboarding plan and protects B after a workout conflict")
    func twoAccounts() async throws {
        let suite = "Migration.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let guest = LocalPersistenceService(userDefaults: defaults)
        TrainingSetupPreferences().save(to: defaults)
        let facade = BetterFit(persistenceService: guest)
        await facade.restoreTrainingPlan(from: defaults)
        let generated = try #require(facade.planManager.getActivePlan())
        let other = TrainingSetupPreferences(goal: .strength).makeTrainingPlan()
        try await guest.savePlan(other)
        try await guest.saveWorkout(Workout(name: "Guest session", isCompleted: true))
        try await guest.saveUserProfile(UserProfile(username: "guest"))
        try await guest.saveBodyMapRecovery(BodyMapRecovery())
        try await guest.saveStreakData(currentStreak: 3, longestStreak: 4, lastWorkoutDate: nil)

        let accountA = MigrationRecorder()
        try await GuestDataMigration.copy(from: defaults, to: accountA) { true }
        let accountB = MigrationRecorder()
        accountB.streak = 19
        accountB.ownedElsewhere = accountA.attempts
        await #expect(throws: MigrationRecorder.Conflict.self) {
            try await GuestDataMigration.copy(from: defaults, to: accountB) { true }
        }
        #expect(accountA.attempts.count == 3)
        #expect(accountA.attempts.contains(other.id))
        #expect(!accountA.attempts.contains(generated.id))
        #expect(accountA.profileAttempted)
        #expect(accountA.recoverySaved)
        #expect(accountA.streak == 3)
        #expect(accountB.attempts.count == 1)
        #expect(!accountB.attempts.contains(generated.id))
        #expect(!accountB.profileAttempted)
        #expect(!accountB.recoverySaved)
        #expect(accountB.streak == 19)
        #expect(try await guest.getPlans().contains { $0.id == generated.id })

        let switched = MigrationRecorder()
        await #expect(throws: CancellationError.self) {
            try await GuestDataMigration.copy(from: defaults, to: switched) { switched.attempts.isEmpty }
        }
        #expect(switched.attempts.count == 1)
        #expect(!switched.profileAttempted)
    }

    @Test("A partial workout import leaves account recovery and streak untouched")
    func partialImport() async throws {
        let suite = "Migration.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let guest = LocalPersistenceService(userDefaults: defaults)
        try await guest.saveWorkout(Workout(name: "First", isCompleted: true))
        try await guest.saveWorkout(Workout(name: "Second", isCompleted: true))
        try await guest.saveBodyMapRecovery(BodyMapRecovery())
        try await guest.saveStreakData(currentStreak: 3, longestStreak: 4, lastWorkoutDate: nil)
        let workouts = try await guest.getWorkouts()
        let account = MigrationRecorder()
        account.ownedElsewhere = [try #require(workouts.last?.id)]
        account.streak = 19

        await #expect(throws: MigrationRecorder.Conflict.self) {
            try await GuestDataMigration.copy(from: defaults, to: account) { true }
        }
        #expect(account.attempts.count == 2)
        #expect(!account.recoverySaved)
        #expect(account.streak == 19)
    }
}

private final class MigrationRecorder: PersistenceProtocol {
    struct Conflict: Error {}
    var attempts = Set<UUID>()
    var ownedElsewhere = Set<UUID>()
    var profileAttempted = false
    var recoverySaved = false
    var streak: Int?

    private func record(_ id: UUID) throws {
        attempts.insert(id)
        if ownedElsewhere.contains(id) { throw Conflict() }
    }

    func saveWorkout(_ workout: Workout) async throws { try record(workout.id) }
    func savePlan(_ plan: TrainingPlan) async throws { try record(plan.id) }
    func saveUserProfile(_ profile: UserProfile) async throws {
        profileAttempted = true
        try record(profile.id)
    }
    func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws { recoverySaved = true }
    func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) async throws {
        streak = currentStreak
    }

    func getWorkouts() async throws -> [Workout] { [] }
    func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] { [] }
    func deleteWorkout(_ workoutId: UUID) async throws {}
    func saveTemplate(_ template: WorkoutTemplate) async throws { try record(template.id) }
    func getTemplates() async throws -> [WorkoutTemplate] { [] }
    func deleteTemplate(_ templateId: UUID) async throws {}
    func getActivePlan() async throws -> TrainingPlan? { nil }
    func getPlans() async throws -> [TrainingPlan] { [] }
    func deletePlan(_ planId: UUID) async throws {}
    func getUserProfile() async throws -> UserProfile? { nil }
    func getBodyMapRecovery() async throws -> BodyMapRecovery? { nil }
    func getStreakData() async throws -> (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) {
        (0, 0, nil)
    }
    func clearAllData() async throws {}
}
