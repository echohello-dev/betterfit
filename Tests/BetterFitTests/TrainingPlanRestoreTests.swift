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

    @Test("An unowned legacy setup cannot complete another account's onboarding")
    func legacySetupNeedsAccountConfirmation() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: "hasCompletedOnboarding")
        TrainingSetupPreferences(goal: .strength).save(to: defaults)
        let account = TrainingSetupScope.account(UUID())
        #expect(account.needsAccountSetup(in: defaults))
        #expect(!TrainingSetupScope.guest.needsAccountSetup(in: defaults))
        TrainingSetupPreferences(goal: .endurance).save(to: defaults, scope: account)
        #expect(!account.needsAccountSetup(in: defaults))
        #expect(TrainingSetupScope.account(UUID()).needsAccountSetup(in: defaults))
        #expect(TrainingSetupPreferences.load(from: defaults)?.goal == .strength)
    }

    @Test("Scheduled sessions resolve to prescribed templates after repairing empty weeks and relaunching")
    @MainActor
    func scheduledTemplates() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let setup = TrainingSetupPreferences(goal: .strength, daysPerWeek: 3, split: .upperLower)
        setup.save(to: defaults)
        let first = await launch(defaults)
        var legacy = try #require(first.planManager.getActivePlan())
        #expect(first.getRecommendedWorkout()?.name == "Upper")
        for index in legacy.weeks.indices { legacy.weeks[index].workouts = [] }
        legacy.currentWeek = 1
        try await first.persistenceService.savePlan(legacy)
        let repaired = await launch(defaults)
        let plan = try #require(repaired.planManager.getActivePlan())
        #expect(plan.id == legacy.id)
        #expect(plan.weeks.map(\.workouts.count) == [3, 3, 3, 3])
        let next = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        next.equipmentSwapManager.setAvailableEquipment([.bodyweight])
        await next.restoreTrainingPlan(from: defaults)
        #expect(next.planManager.getActivePlan() == plan)
        #expect(next.templateManager.getAllTemplates().count == 2)
        let workout = try #require(next.getRecommendedWorkout())
        #expect(workout.name == "Lower")
        let expected = setup.prescribeExercises(for: .lower, equipment: [.bodyweight])
        #expect(workout.exercises.map { $0.exercise.name } == expected.map(\.name))
        #expect(workout.exercises.map { $0.sets.count } == expected.map(\.sets))
        #expect(workout.exercises.first?.sets.first?.reps == setup.targetReps)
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

    @Test("Signing into an account does not save a guest plan into the account")
    @MainActor
    func signedInAccountDoesNotImportGuestPlan() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let guestSetup = TrainingSetupPreferences(goal: .strength)
        guestSetup.save(to: defaults, scope: .guest)
        _ = await launch(defaults)

        let accountSuite = "TrainingPlanRestoreTests.account.\(UUID().uuidString)"
        let accountDefaults = try #require(UserDefaults(suiteName: accountSuite))
        defer { accountDefaults.removePersistentDomain(forName: accountSuite) }
        let accountStorage = LocalPersistenceService(userDefaults: accountDefaults)

        let accountID = UUID()
        let signedIn = BetterFit(persistenceService: accountStorage)
        await signedIn.restoreTrainingPlan(from: defaults, scope: .account(accountID))

        #expect(signedIn.planManager.getActivePlan() == nil)
        #expect(try await accountStorage.getPlans().isEmpty)
        #expect(TrainingSetupPreferences.load(from: defaults, scope: .account(accountID)) == nil)
    }

    @Test("Signed-in account restores its own saved plan without reading guest setup")
    @MainActor
    func signedInAccountRestoresOwnPlanAcrossAccountSwitch() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        TrainingSetupPreferences(goal: .strength).save(to: defaults, scope: .guest)

        let accountASuite = "TrainingPlanRestoreTests.a.\(UUID().uuidString)"
        let accountADefaults = try #require(UserDefaults(suiteName: accountASuite))
        defer { accountADefaults.removePersistentDomain(forName: accountASuite) }
        let accountAStorage = LocalPersistenceService(userDefaults: accountADefaults)
        let existingAPlan = TrainingSetupPreferences(goal: .endurance).makeTrainingPlan()
        try await accountAStorage.savePlan(existingAPlan)

        let accountAID = UUID()
        let accountA = BetterFit(persistenceService: accountAStorage)
        await accountA.restoreTrainingPlan(from: defaults, scope: .account(accountAID))

        #expect(accountA.planManager.getActivePlan()?.id == existingAPlan.id)
        #expect(try await accountAStorage.getPlans().map(\.id) == [existingAPlan.id])

        // Switching to a second account with its own setup stays isolated from both guest and account A.
        let accountBSuite = "TrainingPlanRestoreTests.b.\(UUID().uuidString)"
        let accountBDefaults = try #require(UserDefaults(suiteName: accountBSuite))
        defer { accountBDefaults.removePersistentDomain(forName: accountBSuite) }
        let accountBStorage = LocalPersistenceService(userDefaults: accountBDefaults)
        let accountBID = UUID()
        TrainingSetupPreferences(goal: .hypertrophy).save(to: defaults, scope: .account(accountBID))

        let accountB = BetterFit(persistenceService: accountBStorage)
        await accountB.restoreTrainingPlan(from: defaults, scope: .account(accountBID))

        let planB = try #require(accountB.planManager.getActivePlan())
        #expect(planB.goal == .hypertrophy)
        #expect(planB.id != existingAPlan.id)
        #expect(try await accountBStorage.getPlans().map(\.id) == [planB.id])
        #expect(try await accountAStorage.getPlans().map(\.id) == [existingAPlan.id])
    }

    @Test("Account cycle guest -> A -> B -> guest stays isolated with no writes on absent scoped setup")
    @MainActor
    func guestAccountABGuestCycleStaysIsolated() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 1. Guest completes onboarding
        TrainingSetupPreferences(goal: .strength).save(to: defaults, scope: .guest)
        let guestFirst = await launch(defaults)
        let guestPlanID = try #require(guestFirst.planManager.getActivePlan()?.id)

        // 2. Switch to Account A (no local setup, unordered saved plans in cloud)
        let accountAID = UUID()
        let olderPlan = TrainingSetupPreferences(goal: .generalFitness)
            .makeTrainingPlan(createdDate: Date(timeIntervalSince1970: 1_700_000_000))
        let newerPlan = TrainingSetupPreferences(goal: .endurance)
            .makeTrainingPlan(createdDate: Date(timeIntervalSince1970: 1_700_100_000))
        let accountAStorage = RecordingPlanPersistenceService(plans: [newerPlan, olderPlan])
        let accountA = BetterFit(persistenceService: accountAStorage)
        await accountA.restoreTrainingPlan(from: defaults, scope: .account(accountAID))

        #expect(accountA.planManager.getActivePlan()?.id == newerPlan.id)
        #expect(accountAStorage.savePlanCallCount == 0)
        #expect(TrainingSetupPreferences.load(from: defaults, scope: .account(accountAID)) == nil)

        // 3. Switch to Account B (no local setup, empty cloud) -> no writes, nil active plan
        let accountBID = UUID()
        let accountBStorage = RecordingPlanPersistenceService(plans: [])
        let accountB = BetterFit(persistenceService: accountBStorage)
        await accountB.restoreTrainingPlan(from: defaults, scope: .account(accountBID))

        #expect(accountB.planManager.getActivePlan() == nil)
        #expect(accountBStorage.savePlanCallCount == 0)
        #expect(TrainingSetupPreferences.load(from: defaults, scope: .account(accountBID)) == nil)

        // 4. Sign back out to Guest -> original guest setup and plan remain intact
        let guestAgain = await launch(defaults)
        #expect(guestAgain.planManager.getActivePlan()?.id == guestPlanID)
        #expect(try await guestAgain.persistenceService.getPlans().map(\.id) == [guestPlanID])
    }

    @Test("Stale instance after await does not activate or write plans")
    @MainActor
    func staleInstanceAbortsAfterAwait() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let accountID = UUID()
        TrainingSetupPreferences(goal: .strength).save(to: defaults, scope: .account(accountID))

        let storage = RecordingPlanPersistenceService(plans: [])
        let staleInstance = BetterFit(persistenceService: storage)
        await staleInstance.restoreTrainingPlan(
            from: defaults,
            scope: .account(accountID),
            shouldApply: { false }
        )

        #expect(staleInstance.planManager.getActivePlan() == nil)
        #expect(storage.savePlanCallCount == 0)
        #expect(TrainingSetupPreferences.load(from: defaults, scope: .account(accountID))?.planID == nil)
    }

    @Test("Unordered saved plans resolve deterministically by createdDate then ID tie-break")
    @MainActor
    func unorderedPlansResolveDeterministically() async throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sameDate = Date(timeIntervalSince1970: 1_700_000_000)
        let plan1 = TrainingSetupPreferences(goal: .strength).makeTrainingPlan(createdDate: sameDate)
        let plan2 = TrainingSetupPreferences(goal: .strength).makeTrainingPlan(createdDate: sameDate)
        let expectedID = max(plan1.id.uuidString, plan2.id.uuidString)

        let forward = BetterFit(persistenceService: RecordingPlanPersistenceService(plans: [plan1, plan2]))
        await forward.restoreTrainingPlan(from: defaults, scope: .account(UUID()))

        let reversed = BetterFit(persistenceService: RecordingPlanPersistenceService(plans: [plan2, plan1]))
        await reversed.restoreTrainingPlan(from: defaults, scope: .account(UUID()))

        #expect(forward.planManager.getActivePlan()?.id.uuidString == expectedID)
        #expect(reversed.planManager.getActivePlan()?.id.uuidString == expectedID)
    }
}

private final class RecordingPlanPersistenceService: PersistenceProtocol {
    private var plans: [TrainingPlan]
    private(set) var savePlanCallCount = 0

    init(plans: [TrainingPlan]) {
        self.plans = plans
    }

    func saveWorkout(_ workout: Workout) async throws {}
    func getWorkouts() async throws -> [Workout] { [] }
    func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] { [] }
    func deleteWorkout(_ workoutId: UUID) async throws {}
    func saveTemplate(_ template: WorkoutTemplate) async throws {}
    func getTemplates() async throws -> [WorkoutTemplate] { [] }
    func deleteTemplate(_ templateId: UUID) async throws {}
    func savePlan(_ plan: TrainingPlan) async throws {
        savePlanCallCount += 1
        plans.removeAll { $0.id == plan.id }
        plans.append(plan)
    }
    func getActivePlan() async throws -> TrainingPlan? { plans.first }
    func getPlans() async throws -> [TrainingPlan] { plans }
    func deletePlan(_ planId: UUID) async throws { plans.removeAll { $0.id == planId } }
    func saveUserProfile(_ profile: UserProfile) async throws {}
    func getUserProfile() async throws -> UserProfile? { nil }
    func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {}
    func getBodyMapRecovery() async throws -> BodyMapRecovery? { nil }
    func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) async throws {}
    func getStreakData() async throws -> (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) {
        (0, 0, nil)
    }
    func clearAllData() async throws { plans.removeAll() }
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
