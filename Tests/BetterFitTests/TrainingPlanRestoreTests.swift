import BetterFit
import Foundation
import Testing

@Suite("Training plan restore")
struct TrainingPlanRestoreTests {

    private func makeDefaults() throws -> (UserDefaults, String) {
        let suiteName = "TrainingPlanRestoreTests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suiteName)), suiteName)
    }

    /// A fresh facade over the same storage, as after a relaunch.
    private func launch(_ defaults: UserDefaults) async -> BetterFit {
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        await betterFit.restoreTrainingPlan(from: defaults)
        return betterFit
    }

    @Test("Relaunching restores the same plan instead of adding another")
    @MainActor
    func relaunchReusesPlan() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        TrainingSetupPreferences(goal: .strength).save(to: defaults)

        let first = await launch(defaults)
        let second = await launch(defaults)

        let planID = try #require(first.planManager.getActivePlan()?.id)
        #expect(second.planManager.getActivePlan()?.id == planID)
        #expect(try await second.persistenceService.getPlans().map(\.id) == [planID])
    }

    @Test("Relaunching keeps an adapted plan")
    @MainActor
    func relaunchKeepsAdaptations() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        TrainingSetupPreferences().save(to: defaults)

        let first = await launch(defaults)
        var adapted = try #require(first.planManager.getActivePlan())
        adapted.aiAdapted = true
        adapted.currentWeek = 2
        try await first.persistenceService.savePlan(adapted)

        let second = await launch(defaults)

        #expect(second.planManager.getActivePlan() == adapted)
        #expect(try await second.persistenceService.getPlans() == [adapted])
    }

    @Test("A plan saved before plan IDs were stored is adopted, newest copy first")
    @MainActor
    func adoptsPlanSavedWithoutStoredID() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let startDate = Date(timeIntervalSince1970: 1_700_000_000)
        let setup = TrainingSetupPreferences(startDate: startDate)
        setup.save(to: defaults)

        let storage = LocalPersistenceService(userDefaults: defaults)
        let stale = setup.makeTrainingPlan(createdDate: startDate)
        var adapted = setup.makeTrainingPlan(createdDate: startDate)
        adapted.aiAdapted = true
        try await storage.savePlan(stale)
        try await storage.savePlan(adapted)

        let betterFit = await launch(defaults)

        #expect(betterFit.planManager.getActivePlan() == adapted)
        #expect(TrainingSetupPreferences.load(from: defaults)?.planID == adapted.id)
        #expect(try await storage.getPlans().count == 2)
    }

    @Test("A new setup does not reuse or remove the previous setup's plan")
    @MainActor
    func newSetupKeepsOldPlan() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        TrainingSetupPreferences(goal: .strength).save(to: defaults)
        let first = await launch(defaults)
        let oldID = try #require(first.planManager.getActivePlan()?.id)

        TrainingSetupPreferences(goal: .endurance, startDate: .now).save(to: defaults)
        let second = await launch(defaults)

        let newPlan = try #require(second.planManager.getActivePlan())
        #expect(newPlan.id != oldID)
        #expect(newPlan.goal == .endurance)
        #expect(try await second.persistenceService.getPlans().map(\.id) == [oldID, newPlan.id])
    }

    @Test("Without onboarding preferences no plan is created")
    @MainActor
    func noSetupCreatesNothing() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let betterFit = await launch(defaults)

        #expect(betterFit.planManager.getAllPlans().isEmpty)
    }

    @Test("Restoring a plan preserves persisted workout history")
    @MainActor
    func restorePreservesWorkoutHistory() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        TrainingSetupPreferences(goal: .hypertrophy).save(to: defaults)

        let storage = LocalPersistenceService(userDefaults: defaults)
        let priorWorkout = Workout(
            name: "Prior Push",
            exercises: [
                WorkoutExercise(
                    exercise: Exercise(
                        name: "Bench Press",
                        equipmentRequired: .barbell,
                        muscleGroups: [.chest]
                    ),
                    sets: [ExerciseSet(reps: 8, weight: 80, isCompleted: true)]
                )
            ],
            date: Date(timeIntervalSince1970: 1_700_000_000),
            duration: 2400,
            isCompleted: true
        )
        try await storage.saveWorkout(priorWorkout)

        let betterFit = await launch(defaults)

        #expect(betterFit.planManager.getActivePlan() != nil)
        #expect(try await storage.getWorkouts().map(\.id) == [priorWorkout.id])
    }

    @Test("Failed plan reads do not overwrite persisted setup planID or save duplicates")
    @MainActor
    func failedPlanReadDoesNotReidentifyOrSave() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let existingPlanID = UUID()
        var setup = TrainingSetupPreferences(goal: .strength)
        setup.planID = existingPlanID
        setup.save(to: defaults)

        let failingStorage = FailingPlanPersistenceService()
        let betterFit = BetterFit(persistenceService: failingStorage)
        await betterFit.restoreTrainingPlan(from: defaults)

        #expect(betterFit.planManager.getActivePlan()?.id == existingPlanID)
        #expect(TrainingSetupPreferences.load(from: defaults)?.planID == existingPlanID)
        #expect(failingStorage.savePlanCallCount == 0)
    }
}

private final class FailingPlanPersistenceService: PersistenceProtocol {
    enum StubError: Error { case unavailable }

    private(set) var savePlanCallCount = 0

    func saveWorkout(_ workout: Workout) async throws {}
    func getWorkouts() async throws -> [Workout] { [] }
    func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] { [] }
    func deleteWorkout(_ workoutId: UUID) async throws {}
    func saveTemplate(_ template: WorkoutTemplate) async throws {}
    func getTemplates() async throws -> [WorkoutTemplate] { [] }
    func deleteTemplate(_ templateId: UUID) async throws {}
    func savePlan(_ plan: TrainingPlan) async throws { savePlanCallCount += 1 }
    func getActivePlan() async throws -> TrainingPlan? { throw StubError.unavailable }
    func getPlans() async throws -> [TrainingPlan] { throw StubError.unavailable }
    func deletePlan(_ planId: UUID) async throws {}
    func saveUserProfile(_ profile: UserProfile) async throws {}
    func getUserProfile() async throws -> UserProfile? { nil }
    func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {}
    func getBodyMapRecovery() async throws -> BodyMapRecovery? { nil }
    func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) async throws {}
    func getStreakData() async throws -> (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) {
        (0, 0, nil)
    }
    func clearAllData() async throws {}
}
