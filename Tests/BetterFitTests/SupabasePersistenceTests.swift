import Foundation
import XCTest

@testable import BetterFit

final class SupabasePersistenceTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private let alice = UUID()
    private let bob = UUID()
    private let day = Date(timeIntervalSince1970: 1_790_000_000.25)

    private func service(_ stub: SupabaseStub, _ user: UUID) async throws
        -> SupabasePersistenceService
    {
        SupabasePersistenceService(supabaseClient: try await stub.client(userID: user), storageRoot: root)
    }

    private var exercise: Exercise {
        Exercise(name: "Bench Press", equipmentRequired: .barbell, muscleGroups: [.chest])
    }

    @MainActor
    func testGuestRecoveryAndStreakSurviveAccountSwitches() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stub = SupabaseStub()
        let guest = LocalPersistenceService(userDefaults: defaults)
        let first = try await service(stub, alice)
        let second = try await service(stub, bob)
        let fixtures: [(PersistenceProtocol, RecoveryStatus, Int)] = [
            (guest, .fatigued, 3),
            (first, .slightlyFatigued, 7),
            (second, .sore, 11)
        ]
        for (store, status, best) in fixtures {
            var recovery = BodyMapRecovery()
            recovery.regions[.chest] = status
            try await store.saveBodyMapRecovery(recovery)
            try await store.saveStreakData(currentStreak: 1, longestStreak: best, lastWorkoutDate: Date())
            let app = BetterFit(persistenceService: store)
            await app.initialLoad?.value
            XCTAssertEqual(app.bodyMapManager.getRecoveryStatus(for: .chest), status)
            XCTAssertEqual(app.socialManager.getLongestStreak(), best)
        }

        let returned = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        XCTAssertEqual(returned.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        XCTAssertEqual(returned.socialManager.getLongestStreak(), 3)
    }

    @MainActor
    func testGuestAccountCycleKeepsPlansRecoveryAndStreaksSeparate() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stub = SupabaseStub()
        let guest = LocalPersistenceService(userDefaults: defaults)
        let guestWorkout = Workout(name: "Guest only", duration: 90, isCompleted: true)
        try await guest.saveWorkout(guestWorkout)
        let first = try await service(stub, alice)
        let second = try await service(stub, bob)
        struct Fixture {
            let store: PersistenceProtocol
            let scope: TrainingSetupScope
            let status: RecoveryStatus
            let best: Int
        }
        let fixtures = [
            Fixture(store: guest, scope: .guest, status: .fatigued, best: 3),
            Fixture(store: first, scope: .account(alice), status: .slightlyFatigued, best: 7),
            Fixture(store: second, scope: .account(bob), status: .sore, best: 11)
        ]
        var planIDs = [UUID]()
        for fixture in fixtures {
            TrainingSetupPreferences(goal: .strength).save(to: defaults, scope: fixture.scope)
            var recovery = BodyMapRecovery()
            recovery.regions[.chest] = fixture.status
            try await fixture.store.saveBodyMapRecovery(recovery)
            try await fixture.store.saveStreakData(currentStreak: 1, longestStreak: fixture.best, lastWorkoutDate: Date())
            let app = BetterFit(persistenceService: fixture.store)
            await app.restoreTrainingPlan(from: defaults, scope: fixture.scope)
            let expectedIDs = fixture.scope == .guest ? [guestWorkout.id] : []
            XCTAssertEqual(app.getWorkoutHistory().map(\.id), expectedIDs)
            XCTAssertTrue(stub.rows("workouts").isEmpty)
            planIDs.append(try XCTUnwrap(app.planManager.getActivePlan()?.id))
            XCTAssertEqual(app.bodyMapManager.getRecoveryStatus(for: .chest), fixture.status)
            XCTAssertEqual(app.socialManager.getLongestStreak(), fixture.best)
        }
        XCTAssertEqual(Set(planIDs).count, 3)
        let returned = BetterFit(persistenceService: guest)
        await returned.restoreTrainingPlan(from: defaults, scope: .guest)
        XCTAssertEqual(returned.getWorkoutHistory().map(\.id), [guestWorkout.id])
        XCTAssertTrue(stub.rows("workouts").isEmpty)
        XCTAssertEqual(returned.planManager.getActivePlan()?.id, planIDs[0])
        XCTAssertEqual(returned.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        XCTAssertEqual(returned.socialManager.getLongestStreak(), 3)
        for (index, fixture) in fixtures.enumerated() {
            let plans = try await fixture.store.getPlans()
            XCTAssertEqual(plans.map(\.id), [planIDs[index]])
        }
    }

    func testEmptyQuickWorkoutRetainsNoCreditAfterSync() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let quick = Workout(name: "Quick workout", duration: 90, isCompleted: true, tracksSets: true)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", longestStreak: 7))
        XCTAssertFalse(quick.earnsTrainingCredit)
        try await cloud.saveWorkout(quick)
        XCTAssertEqual(stub.rows("workouts").first?["tracks_sets"] as? Bool, true)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)

        let app = BetterFit(persistenceService: try await service(stub, alice))
        await app.initialLoad?.value
        let restored = try XCTUnwrap(app.getWorkoutHistory().first)
        XCTAssertEqual(restored.id, quick.id)
        XCTAssertEqual(restored.tracksSets, true)
        XCTAssertFalse(restored.earnsTrainingCredit)
        XCTAssertEqual(app.socialManager.getCurrentStreak(), 0)
        XCTAssertEqual(app.socialManager.getLongestStreak(), 7)
        XCTAssertNil(app.socialManager.getLastWorkoutDate())
    }

    func testLegacySchemaKeepsTaggedWorkoutPendingUntilRetry() async throws {
        let stub = SupabaseStub()
        stub.useLegacySchema(true)
        let cloud = try await service(stub, alice)
        let quick = Workout(name: "Quick workout", date: day, duration: 90, isCompleted: true, tracksSets: true)
        let legacy = Workout(name: "Quick workout", date: day, duration: 90, isCompleted: true)
        try await cloud.saveWorkout(legacy)
        do {
            try await cloud.saveWorkout(quick)
            XCTFail("An unsupported marker must not be silently discarded")
        } catch {}
        XCTAssertEqual(cloud.pendingWorkouts(), [quick])
        XCTAssertEqual(stub.rows("workouts").count, 1)
        XCTAssertNil(stub.rows("workouts").first?["tracks_sets"])

        stub.useLegacySchema(false)
        let app = BetterFit(persistenceService: try await service(stub, alice))
        await app.initialLoad?.value
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        let cardio = Workout(name: "Run", duration: 90, isCompleted: true, tracksSets: false)
        try await cloud.saveWorkout(cardio)
        let history = try await cloud.getWorkouts()
        XCTAssertEqual(history.count, 3)
        XCTAssertEqual(history.first { $0.id == cardio.id }?.tracksSets, false)
        XCTAssertEqual(Set(history.filter(\.earnsTrainingCredit).map(\.id)), [legacy.id, cardio.id])
    }

    func testWorkoutRoundTripsNestedDateAndOptionalFields() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let full = Workout(
            name: "Push",
            exercises: [
                WorkoutExercise(
                    exercise: exercise,
                    sets: [ExerciseSet(reps: 5, weight: 100, isCompleted: true, timestamp: day)],
                    notes: "paused")
            ],
            date: day, duration: 1800, isCompleted: true, templateId: UUID())
        let bare = Workout(name: "Empty", date: day.addingTimeInterval(-86_400))

        try await cloud.saveWorkout(full)
        try await cloud.saveWorkout(bare)
        let loaded = try await cloud.getWorkouts()

        XCTAssertEqual(Set(loaded.map(\.id)), [full.id, bare.id])
        let push = try XCTUnwrap(loaded.first { $0.id == full.id })
        XCTAssertEqual(push.templateId, full.templateId)
        XCTAssertEqual(push.duration, 1800)
        XCTAssertTrue(push.isCompleted)
        XCTAssertEqual(push.date.timeIntervalSince1970, day.timeIntervalSince1970, accuracy: 0.01)
        XCTAssertEqual(push.exercises.first?.notes, "paused")
        XCTAssertEqual(push.exercises.first?.sets.first?.weight, 100)
        let empty = try XCTUnwrap(loaded.first { $0.id == bare.id })
        XCTAssertNil(empty.duration)
        XCTAssertNil(empty.templateId)
    }

    func testDecodesRowsAsPostgresReturnsThem() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        stub.insert(
            [
                "id": UUID().uuidString, "user_id": alice.uuidString, "name": "Row",
                "exercises": [Any](), "date": "2026-09-20T06:00:00+00:00",
                "duration": NSNull(), "is_completed": true, "template_id": NSNull(),
                "created_at": "2026-09-20T06:00:00.123456+00:00",
            ], into: "workouts")
        stub.insert(
            [
                "user_id": alice.uuidString, "current_streak": 2, "longest_streak": 4,
                "last_workout_date": "2026-09-20T06:00:00.123456+00:00",
            ], into: "streak_data")

        let loadedCount = try await cloud.getWorkouts().count
        let streak = try await cloud.getStreakData()

        XCTAssertEqual(loadedCount, 1)
        XCTAssertNotNil(streak.lastWorkoutDate)
    }

    func testOneUnreadableRowDoesNotHideTheOthers() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        try await cloud.saveWorkout(Workout(name: "Good"))
        stub.insert(["id": "not-a-uuid", "user_id": alice.uuidString], into: "workouts")

        let names = try await cloud.getWorkouts().map(\.name)

        XCTAssertEqual(names, ["Good"])
    }

    func testTemplatePlanProfileRecoveryAndStreakRoundTrip() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let template = WorkoutTemplate(
            name: "T", description: "d",
            exercises: [TemplateExercise(exercise: exercise, targetSets: [TargetSet(reps: 8)])],
            tags: ["a"], createdDate: day, lastUsedDate: day)
        let plan = TrainingPlan(
            name: "P", weeks: [TrainingWeek(weekNumber: 1, workouts: [template.id])],
            currentWeek: 1, goal: .strength, createdDate: day, aiAdapted: true)
        var recovery = BodyMapRecovery()
        recovery.regions[.chest] = .fatigued

        try await cloud.saveTemplate(template)
        try await cloud.savePlan(plan)
        try await cloud.saveUserProfile(UserProfile(username: "User", totalWorkouts: 3))
        try await cloud.saveBodyMapRecovery(recovery)
        try await cloud.saveStreakData(currentStreak: 2, longestStreak: 3, lastWorkoutDate: day)

        let templates = try await cloud.getTemplates()
        let activePlan = try await cloud.getActivePlan()
        let profile = try await cloud.getUserProfile()
        let loadedRecovery = try await cloud.getBodyMapRecovery()
        let streak = try await cloud.getStreakData()

        XCTAssertEqual(templates.first?.tags, ["a"])
        XCTAssertEqual(templates.first?.exercises.first?.targetSets.first?.reps, 8)
        XCTAssertNotNil(templates.first?.lastUsedDate)
        XCTAssertEqual(activePlan?.weeks.first?.workouts, [template.id])
        XCTAssertEqual(activePlan?.aiAdapted, true)
        XCTAssertEqual(profile?.username, "User")
        XCTAssertEqual(profile?.totalWorkouts, 3)
        XCTAssertEqual(loadedRecovery?.regions[.chest], .fatigued)
        XCTAssertEqual(streak.currentStreak, 2)
    }

    func testDefaultProfilesDoNotCollideAcrossAccounts() async throws {
        let stub = SupabaseStub()
        let first = try await service(stub, alice)
        let second = try await service(stub, bob)

        try await first.saveUserProfile(UserProfile(username: "User"))
        try await first.saveUserProfile(UserProfile(username: "User", totalWorkouts: 1))
        try await second.saveUserProfile(UserProfile(username: "User"))

        let usernames = stub.rows("user_profiles").map { $0["username"] as? String }
        XCTAssertEqual(usernames.count, 2)
        XCTAssertEqual(Set(usernames).count, 2)
    }

    func testEachAccountReadsOnlyItsOwnRows() async throws {
        let stub = SupabaseStub()
        let first = try await service(stub, alice)
        let second = try await service(stub, bob)
        try await first.saveWorkout(Workout(name: "Alice"))

        let others = try await second.getWorkouts()

        XCTAssertTrue(others.isEmpty)
    }

    @MainActor
    func testGuestHistoryStaysLocalAcrossAccountSwitchAndRelaunch() async throws {
        let suite = "betterfit.guest-retention.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let guest = LocalPersistenceService(userDefaults: defaults)
        let guestWorkout = Workout(name: "Guest only", exercises: [WorkoutExercise(
            exercise: exercise, sets: [ExerciseSet(reps: 8, weight: 10, isCompleted: true)])], isCompleted: true)
        let guestApp = BetterFit(persistenceService: guest)
        XCTAssertTrue(guestApp.completeWorkout(guestWorkout, saveToHealthKit: false))

        let stub = SupabaseStub()
        let client = try await stub.client(userID: alice)
        let first = SupabasePersistenceService(supabaseClient: client, accountID: alice, storageRoot: root)
        let signedIn = BetterFit(persistenceService: first)
        await signedIn.initialLoad?.value
        XCTAssertTrue(signedIn.getWorkoutHistory().isEmpty)
        XCTAssertTrue(stub.rows("workouts").isEmpty, "Signing in must not upload guest workouts under #168")
        let firstWorkout = Workout(name: "Account A", isCompleted: true)
        try await first.saveWorkout(firstWorkout)

        // Await an actual auth-client account change before selecting the new
        // destination. The old service must not follow that client into B.
        _ = try await client.auth.signIn(email: "\(bob.uuidString)@example.com", password: "x")
        do {
            _ = try await first.getWorkouts()
            XCTFail("An A-bound service must reject the new B session")
        } catch {}
        do {
            try await first.saveWorkout(Workout(name: "Wrong destination"))
            XCTFail("An A-bound service must not write to B after the async switch")
        } catch {}
        let second = SupabasePersistenceService(supabaseClient: client, accountID: bob, storageRoot: root)
        let secondApp = BetterFit(persistenceService: second)
        await secondApp.initialLoad?.value
        XCTAssertTrue(secondApp.getWorkoutHistory().isEmpty)
        let secondWorkout = Workout(name: "Account B", isCompleted: true)
        try await second.saveWorkout(secondWorkout)

        let returnedGuest = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        XCTAssertEqual(returnedGuest.getWorkoutHistory().map(\.id), [guestWorkout.id])
        let retainedRecovery = try await guest.getBodyMapRecovery()
        XCTAssertEqual(retainedRecovery?.regions[.chest], .fatigued)
        XCTAssertEqual(try guest.getWorkoutsSynchronously().map(\.id), [guestWorkout.id])

        let relaunchedA = BetterFit(persistenceService: try await service(stub, alice))
        let relaunchedB = BetterFit(persistenceService: try await service(stub, bob))
        await relaunchedA.initialLoad?.value
        await relaunchedB.initialLoad?.value
        XCTAssertEqual(relaunchedA.getWorkoutHistory().map(\.id), [firstWorkout.id])
        XCTAssertEqual(relaunchedB.getWorkoutHistory().map(\.id), [secondWorkout.id])
        XCTAssertEqual(stub.rows("workouts").count, 2)
        XCTAssertFalse(stub.rows("workouts").contains { $0["name"] as? String == guestWorkout.name })
        XCTAssertEqual(BetterFit(persistenceService: guest).getWorkoutHistory().map(\.id), [guestWorkout.id])
    }

    func testServiceBoundToOneAccountRefusesAnotherSession() async throws {
        let stub = SupabaseStub()
        let cloud = SupabasePersistenceService(
            supabaseClient: try await stub.client(userID: bob), accountID: alice)

        do {
            try await cloud.saveWorkout(Workout(name: "Alice"))
            XCTFail("expected the save to be refused")
        } catch {}

        XCTAssertTrue(stub.rows("workouts").isEmpty)
    }
}

// MARK: - Offline persistence

extension SupabasePersistenceTests {
    func testOfflineRelaunchRetriesOnlyForOwnerAndLeavesGuestAlone() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let guest = LocalPersistenceService(userDefaults: defaults)
        try guest.saveWorkoutSynchronously(Workout(name: "Guest"))
        let stub = SupabaseStub()
        let first = try await service(stub, alice)
        let workout = Workout(name: "Offline", date: day)
        stub.fail("workouts")
        do {
            try await first.saveWorkout(workout)
            XCTFail("Expected the network error")
        } catch {}
        XCTAssertEqual(first.pendingWorkouts(), [workout])
        let other = BetterFit(persistenceService: try await service(stub, bob))
        await other.initialLoad?.value
        XCTAssertTrue(other.getWorkoutHistory().isEmpty)
        XCTAssertTrue(stub.rows("workouts").isEmpty)

        stub.recover()
        let restored = try await service(stub, alice)
        let app = BetterFit(persistenceService: restored)
        XCTAssertEqual(app.getWorkoutHistory(), [workout])
        await app.initialLoad?.value
        XCTAssertTrue(restored.pendingWorkouts().isEmpty)
        let next = BetterFit(persistenceService: try await service(stub, alice))
        await next.initialLoad?.value
        XCTAssertEqual(next.getWorkoutHistory(), [workout])
        XCTAssertEqual(stub.rows("workouts").count, 1)
        XCTAssertEqual(try guest.getWorkoutsSynchronously().map(\.name), ["Guest"])
    }

    func testRejectedWorkoutCreditsRemoteProgressOnlyAfterSuccessfulRetry() async throws {
        let stub = SupabaseStub()
        stub.useLegacySchema(true)
        let cloud = try await service(stub, alice)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 4))
        try await cloud.saveStreakData(currentStreak: 0, longestStreak: 8, lastWorkoutDate: nil)
        let logged = ExerciseSet(reps: 8, weight: 20, isCompleted: true)
        let workout = Workout(
            name: "Tracked", exercises: [WorkoutExercise(exercise: exercise, sets: [logged])],
            isCompleted: true, tracksSets: true
        )

        func checkRemote(accepted: Bool, line: UInt = #line) async throws {
            let profile = try await cloud.getUserProfile()
            let streak = try await cloud.getStreakData()
            XCTAssertEqual(profile?.totalWorkouts, accepted ? 5 : 4, line: line)
            XCTAssertEqual(streak.currentStreak, accepted ? 1 : 0, line: line)
            XCTAssertEqual(streak.longestStreak, 8, line: line)
            XCTAssertEqual(stub.rows("workouts").count, accepted ? 1 : 0, line: line)
            XCTAssertEqual(cloud.pendingWorkouts().map(\.id), accepted ? [] : [workout.id], line: line)
        }

        do {
            let app = BetterFit(persistenceService: cloud)
            await app.initialLoad?.value
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
            for _ in 0..<200 {
                if !stub.rows("body_map_recovery").isEmpty { break }
                try await Task.sleep(nanoseconds: 25_000_000)
            }
            XCTAssertFalse(stub.rows("body_map_recovery").isEmpty)
            try await checkRemote(accepted: false)
        }
        for accepted in [false, true, true] {
            stub.useLegacySchema(!accepted)
            let app = BetterFit(persistenceService: try await service(stub, alice))
            await app.initialLoad?.value
            XCTAssertEqual(app.getWorkoutHistory().map(\.id), [workout.id])
            try await checkRemote(accepted: accepted)
        }
    }

    func testUploadedWorkoutReplaysMissingProgressOnlyOnceForItsOwner() async throws {
        let stub = SupabaseStub()
        let workout = Workout(name: "Offline", isCompleted: true)
        do {
            let cloud = try await service(stub, alice)
            try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 4))
            try await cloud.saveStreakData(currentStreak: 0, longestStreak: 8, lastWorkoutDate: nil)
            stub.fail("user_profiles", "streak_data")
            let app = BetterFit(persistenceService: cloud)
            await app.initialLoad?.value
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
            for _ in 0..<200 {
                if cloud.pendingWorkouts().isEmpty && !stub.rows("body_map_recovery").isEmpty { break }
                try await Task.sleep(nanoseconds: 25_000_000)
            }
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
            XCTAssertEqual(stub.rows("workouts").count, 1)
        }

        stub.fail("workouts", "user_profiles", "streak_data")
        let offline = BetterFit(persistenceService: try await service(stub, alice))
        await offline.initialLoad?.value
        stub.recover()
        let other = BetterFit(persistenceService: try await service(stub, bob))
        await other.initialLoad?.value
        XCTAssertTrue(other.getWorkoutHistory().isEmpty)
        XCTAssertEqual(other.socialManager.getUserProfile().totalWorkouts, 0)
        XCTAssertEqual(other.socialManager.getCurrentStreak(), 0)

        for _ in 0..<2 {
            let cloud = try await service(stub, alice)
            let app = BetterFit(persistenceService: cloud)
            await app.initialLoad?.value
            XCTAssertEqual(app.getWorkoutHistory().map(\.id), [workout.id])
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 5)
            XCTAssertEqual(app.socialManager.getCurrentStreak(), 1)
            XCTAssertEqual(app.socialManager.getLongestStreak(), 8)
            XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
        }
    }

    func testCompletionStagesBeforeReturningAndRefusesFailedWrite() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        let workout = Workout(name: "Session", duration: 90)
        app.startWorkout(workout)
        let drafts = WorkoutDraftStore(directory: root.appendingPathExtension("drafts"), scope: alice.uuidString)
        defer { try? drafts.clear() }
        let draft = WorkoutDraft(workout: workout)
        try drafts.save(draft)
        var completedWorkout = workout
        completedWorkout.isCompleted = true
        try Data().write(to: root)
        XCTAssertFalse(app.completeWorkout(completedWorkout, saveToHealthKit: false))
        XCTAssertTrue(app.getWorkoutHistory().isEmpty)
        XCTAssertEqual(app.getActiveWorkout()?.id, workout.id)
        XCTAssertEqual(try drafts.load(), draft)
        try FileManager.default.removeItem(at: root)
        stub.fail("workouts")
        XCTAssertTrue(app.completeWorkout(completedWorkout, saveToHealthKit: false))
        XCTAssertEqual(cloud.pendingWorkouts(), [completedWorkout])
        XCTAssertTrue(WorkoutProgressJournal(store: cloud).awaitsUpload(workout.id))
        XCTAssertEqual(cloud.pendingCompletions().first?.firstCredit, false)
        XCTAssertTrue(app.completeWorkout(completedWorkout, saveToHealthKit: false))
        XCTAssertEqual(cloud.pendingCompletions().first?.firstCredit, false)
        XCTAssertNil(app.getActiveWorkout())
        let stagedIDs = Set(cloud.pendingWorkouts().filter(\.isCompleted).map(\.id))
        XCTAssertNil(try drafts.load(completedWorkoutIDs: stagedIDs))
    }

    func testOfflineRelaunchClearsDraftUsingSynchronouslyStagedCompletion() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        let workout = Workout(name: "Offline session")
        let drafts = WorkoutDraftStore(directory: root.appendingPathExtension("drafts"), scope: alice.uuidString)
        defer { try? drafts.clear() }
        try drafts.save(WorkoutDraft(workout: workout))
        var completed = workout
        completed.isCompleted = true
        stub.fail("workouts")
        XCTAssertTrue(app.completeWorkout(completed, saveToHealthKit: false))

        let relaunched = BetterFit(persistenceService: try await service(stub, alice))
        // Do not await initialLoad or call remote history before checking drafts.
        let completedIDs = Set(relaunched.getWorkoutHistory().filter(\.isCompleted).map(\.id))
        XCTAssertEqual(completedIDs, [workout.id])
        XCTAssertNil(try drafts.load(completedWorkoutIDs: completedIDs))
        XCTAssertNil(try drafts.load())
        await relaunched.initialLoad?.value
    }

    func testHistoryFailureDoesNotBlockProfileOrRecovery() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 5))
        var recovery = BodyMapRecovery()
        recovery.regions[.chest] = .fatigued
        try await cloud.saveBodyMapRecovery(recovery)
        stub.fail("workouts")
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 5)
        XCTAssertEqual(app.bodyMapManager.getRecoveryMap().regions[.chest], .fatigued)
    }
}

// MARK: - Cross-device progress

extension SupabasePersistenceTests {
    func testMissingCreditRPCLeavesJournalUntilNextLaunch() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let file = try XCTUnwrap(cloud.progressFile)
        stub.fail("credit_workouts")
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        XCTAssertTrue(app.completeWorkout(Workout(name: "Run", isCompleted: true), saveToHealthKit: false))
        for _ in 0..<200 {
            if stub.finishedWrites > 0 { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertGreaterThan(stub.finishedWrites, 0)
        XCTAssertEqual(stub.rows("workouts").count, 1)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        XCTAssertTrue(stub.rows("user_profiles").isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        stub.recover()
        for _ in 0..<2 {
            let restored = BetterFit(persistenceService: try await service(stub, alice))
            await restored.initialLoad?.value
            XCTAssertEqual(restored.socialManager.getUserProfile().totalWorkouts, 1)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }

    func testDistinctDeviceFinishesSurviveRejectedProfileWrite() async throws {
        try await verifyProfileRecovery(lostReply: false)
    }

    func testLostProfileReplyDoesNotRepeatCredit() async throws {
        try await verifyProfileRecovery(lostReply: true)
    }

    private func verifyProfileRecovery(lostReply: Bool) async throws {
        let stub = SupabaseStub()
        let first = try await service(stub, alice)
        try await first.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 40))
        let second = SupabasePersistenceService(
            supabaseClient: try await stub.client(userID: alice), storageRoot: root.appendingPathComponent("other"))
        let deviceA = BetterFit(persistenceService: first)
        let deviceB = BetterFit(persistenceService: second)
        await deviceA.initialLoad?.value
        await deviceB.initialLoad?.value
        for app in [deviceA, deviceB] {
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 40)
        }

        func finish(_ app: BetterFit) async throws {
            let before = stub.finishedWrites
            let workout = Workout(name: "Synthetic", duration: 90, isCompleted: true, tracksSets: false)
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
            for _ in 0..<200 {
                if stub.finishedWrites > before { return }
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTFail("Completion did not reach recovery persistence")
        }

        if lostReply { stub.loseProfileReply(true) } else { stub.fail("user_profiles") }
        try await finish(deviceA)
        stub.recover()
        stub.loseProfileReply(false)
        let stored = try await first.getUserProfile()
        XCTAssertEqual(stored?.totalWorkouts, lostReply ? 41 : 40)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(first.progressFile).path))
        if !lostReply { try await finish(deviceB) }
        let expected = lostReply ? 1 : 2
        for _ in 0..<2 {
            let app = BetterFit(persistenceService: try await service(stub, alice))
            await app.initialLoad?.value
            let history = app.getWorkoutHistory()
            XCTAssertEqual(Set(history.map(\.id)).count, expected)
            XCTAssertEqual(WeeklyTargetsSummary(workouts: history, now: Date()).workoutsDone, expected)
            let remote = try await first.getUserProfile()
            XCTAssertEqual(remote?.totalWorkouts, 40 + expected)
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 40 + expected)
            XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(first.progressFile).path))
        }
    }
}

// MARK: - Historical and deleted workouts

extension SupabasePersistenceTests {
    func testLoadedLegacyWorkoutKeepsAbsoluteTotal() async throws { try await upgradeProbe(outage: false) }
    func testLegacyRetryAfterFailedHistoryReadKeepsAbsoluteTotal() async throws { try await upgradeProbe(outage: true) }

    private func upgradeProbe(outage: Bool) async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let workout = Workout(name: "Legacy", duration: 90, isCompleted: true)
        stub.insert(["id": workout.id.uuidString, "user_id": alice.uuidString, "name": workout.name,
                     "date": ISO8601DateFormatter().string(from: workout.date), "duration": 90,
                     "exercises": [], "is_completed": true, "profile_credited": NSNull()], into: "workouts")
        stub.insert(["id": UUID().uuidString, "user_id": alice.uuidString, "username": "User",
                     "total_workouts": 40, "active_challenges": [], "longest_streak": 8,
                     "current_streak": 1], into: "user_profiles")
        if outage { stub.fail("workouts") }
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        XCTAssertEqual(app.getWorkoutHistory().count, outage ? 0 : 1)
        XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 40)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
        stub.recover()
        if outage { stub.fail("credit_workouts") }
        XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
        for _ in 0..<200 {
            if stub.finishedWrites > 0 { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertGreaterThan(stub.finishedWrites, 0)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        if outage {
            XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
            stub.recover()
        }
        for _ in 0..<2 {
            let relaunched = BetterFit(persistenceService: try await service(stub, alice))
            await relaunched.initialLoad?.value
            XCTAssertEqual(relaunched.getWorkoutHistory().map(\.id), [workout.id])
            XCTAssertEqual(relaunched.socialManager.getUserProfile().totalWorkouts, 40)
        }
    }

    func testDeletedPendingCreditDoesNotBlockNextWorkout() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 40))
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        let old = Workout(name: "Deleted", isCompleted: true)
        stub.fail("credit_workouts")
        let valid = Workout(name: "Valid", isCompleted: true)
        for workout in [old, valid, valid] {
            let before = stub.finishedWrites
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
            for _ in 0..<200 {
                if stub.finishedWrites > before { break }
                try await Task.sleep(nanoseconds: 25_000_000)
            }
            XCTAssertGreaterThan(stub.finishedWrites, before)
            if workout.id == old.id {
                XCTAssertEqual(stub.rows("workouts").count, 1)
                XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
                try await cloud.deleteWorkout(old.id)
                stub.recover()
            }
        }
        XCTAssertEqual(stub.rows("workouts").count, 1)
        for _ in 0..<2 {
            let relaunched = BetterFit(persistenceService: try await service(stub, alice))
            await relaunched.initialLoad?.value
            let history = relaunched.getWorkoutHistory()
            XCTAssertEqual(history.map(\.id), [valid.id])
            XCTAssertEqual(WeeklyTargetsSummary(workouts: history, now: valid.date).workoutsDone, 1)
            XCTAssertEqual(relaunched.socialManager.getUserProfile().totalWorkouts, 41)
            XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
        }
    }
}

extension SupabasePersistenceTests {
    func testCreditSkipsMissingAndForeignIDsWithoutChangingUnmatchedProfiles() async throws {
        let stub = SupabaseStub()
        let owner = try await service(stub, alice)
        let other = try await service(stub, bob)
        let foreign = Workout(name: "Other", isCompleted: true)
        try await other.saveWorkout(foreign)
        let profile = UserProfile(username: "Synthetic", totalWorkouts: 40)
        let unmatched: Set<UUID> = [foreign.id, UUID()]
        let absent = try await owner.creditWorkouts(unmatched, pending: [], profile: profile)
        XCTAssertEqual(absent, 0)
        XCTAssertTrue(stub.rows("user_profiles").isEmpty)
        try await owner.saveUserProfile(profile)
        var changed = profile
        changed.currentStreak = 5
        let unchanged = try await owner.creditWorkouts(unmatched, pending: [], profile: changed)
        XCTAssertEqual(unchanged, 40)
        let stored = try await owner.getUserProfile()
        XCTAssertEqual(stored?.currentStreak, profile.currentStreak)
        let valid = Workout(name: "Owned", isCompleted: true)
        try await owner.saveWorkout(valid)
        let total = try await owner.creditWorkouts(unmatched.union([valid.id]), pending: [], profile: profile)
        XCTAssertEqual(total, 41)
        let otherTotal = try await other.creditWorkouts([foreign.id], pending: [], profile: UserProfile(username: "Other"))
        XCTAssertEqual(otherTotal, 1)
    }

    func testDeletedPendingIDDoesNotBlockNextCredit() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 40))
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        let old = Workout(name: "Deleted", isCompleted: true)
        stub.fail("credit_workouts")
        for workout in [old, Workout(name: "Valid", isCompleted: true)] {
            let before = stub.finishedWrites
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
            for _ in 0..<200 {
                if stub.finishedWrites > before { break }
                try await Task.sleep(nanoseconds: 25_000_000)
            }
            XCTAssertGreaterThan(stub.finishedWrites, before)
            if workout.id == old.id {
                try await cloud.deleteWorkout(old.id)
                stub.recover()
            }
        }
        XCTAssertEqual(stub.rows("workouts").count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
        for _ in 0..<2 {
            let relaunched = BetterFit(persistenceService: try await service(stub, alice))
            await relaunched.initialLoad?.value
            XCTAssertEqual(relaunched.socialManager.getUserProfile().totalWorkouts, 41)
        }
    }
}

// MARK: - Legacy upgrade

extension SupabasePersistenceTests {
    // Model the migration marker on a completed non-set row from the legacy client.
    private func seedLegacyProfile(_ stub: SupabaseStub) -> Workout {
        let workout = Workout(name: "Legacy", duration: 90, isCompleted: true)
        stub.insert(["id": workout.id.uuidString, "user_id": alice.uuidString, "name": workout.name,
                     "date": ISO8601DateFormatter().string(from: workout.date), "duration": 90,
                     "exercises": [], "is_completed": true, "profile_credited": NSNull()], into: "workouts")
        stub.insert(["id": UUID().uuidString, "user_id": alice.uuidString, "username": "User",
                     "total_workouts": 40, "active_challenges": [], "longest_streak": 8,
                     "current_streak": 1], into: "user_profiles")
        return workout
    }

    func testLegacyRetryAfterHydrationDoesNotRecredit() async throws {
        try await verifyLegacyRetry(historyUnavailable: false)
    }

    func testLegacyRetryAfterFailedHistoryDoesNotRecredit() async throws {
        try await verifyLegacyRetry(historyUnavailable: true)
    }

    private func verifyLegacyRetry(historyUnavailable: Bool) async throws {
        let stub = SupabaseStub()
        let historical = seedLegacyProfile(stub)
        let cloud = try await service(stub, alice)
        if historyUnavailable { stub.fail("workouts") }
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        XCTAssertEqual(app.getWorkoutHistory().count, historyUnavailable ? 0 : 1)
        XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 40)
        stub.recover()
        let fresh = Workout(name: "New", duration: 90, isCompleted: true)
        for workout in [historical, fresh] {
            let before = stub.finishedWrites
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
            for _ in 0..<200 {
                if stub.finishedWrites > before { break }
                try await Task.sleep(nanoseconds: 25_000_000)
            }
            XCTAssertGreaterThan(stub.finishedWrites, before)
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
            let stored = try await cloud.getUserProfile()
            XCTAssertEqual(stored?.totalWorkouts, workout.id == historical.id ? 40 : 41)
            let old = stub.rows("workouts").first { $0["id"] as? String == historical.id.uuidString }
            XCTAssertTrue(old?["profile_credited"] is NSNull)
        }
        for _ in 0..<2 {
            let restored = BetterFit(persistenceService: try await service(stub, alice))
            await restored.initialLoad?.value
            XCTAssertEqual(Set(restored.getWorkoutHistory().map(\.id)), [historical.id, fresh.id])
            XCTAssertEqual(restored.socialManager.getUserProfile().totalWorkouts, 41)
        }
    }

    func testStagedFirstCreditSurvivesExitBeforeJournalAndRejectedRetry() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 4))
        var workout = Workout(name: "Quick", duration: 90, isCompleted: true, tracksSets: true)
        try await cloud.saveWorkout(workout)
        workout.exercises = [WorkoutExercise(exercise: exercise, sets: [ExerciseSet(reps: 8, isCompleted: true)])]
        // Simulate termination immediately after the atomic stage, before progress.record.
        try cloud.stage(workout, firstCredit: true)
        workout.name = "Edited before journal"
        try cloud.stage(workout, firstCredit: false)
        XCTAssertEqual(cloud.pendingCompletions().first?.firstCredit, true)
        XCTAssertFalse(WorkoutProgressJournal(store: cloud).awaitsUpload(workout.id))

        let other = BetterFit(persistenceService: try await service(stub, bob))
        await other.initialLoad?.value
        XCTAssertTrue(other.getWorkoutHistory().isEmpty)
        XCTAssertEqual(other.socialManager.getUserProfile().totalWorkouts, 0)
        XCTAssertEqual(cloud.pendingWorkouts(), [workout])

        stub.fail("workouts")
        let offline = BetterFit(persistenceService: try await service(stub, alice))
        await offline.initialLoad?.value
        XCTAssertTrue(WorkoutProgressJournal(store: cloud).awaitsUpload(workout.id))
        XCTAssertEqual(offline.socialManager.getUserProfile().totalWorkouts, 4)
        XCTAssertEqual(cloud.pendingCompletions().first?.firstCredit, false)
        let file = root.appendingPathComponent("BetterFit/Pending/\(alice)/\(workout.id)")
        let handedOff = try Data(contentsOf: file)
        stub.recover()
        for launch in 0..<3 {
            let app = BetterFit(persistenceService: try await service(stub, alice))
            await app.initialLoad?.value
            XCTAssertEqual(app.getWorkoutHistory().map(\.id), [workout.id])
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 5)
            XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(cloud.progressFile).path))
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
            XCTAssertEqual(stub.rows("workouts").count, 1)
            if launch == 0 {
                // Simulate a leftover staged file after the server acknowledged credit.
                try handedOff.write(to: file, options: .atomic)
                try await cloud.saveStreakData(currentStreak: 0, longestStreak: 8, lastWorkoutDate: nil)
            } else {
                let streak = try await cloud.getStreakData()
                XCTAssertNil(streak.lastWorkoutDate)
                if launch == 1 { try cloud.stage(workout, firstCredit: false) }
            }
        }
    }

    func testBlockedJournalKeepsCreditStagedUntilRelaunch() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        let directory = try XCTUnwrap(cloud.progressFile).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: directory)
        let workout = Workout(name: "Run", duration: 90, isCompleted: true)
        XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false))
        for _ in 0..<200 {
            if stub.finishedWrites > 0 { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertGreaterThan(stub.finishedWrites, 0)
        XCTAssertTrue(stub.rows("workouts").isEmpty)
        XCTAssertEqual(cloud.pendingCompletions().first?.firstCredit, true)
        try FileManager.default.removeItem(at: directory)
        let restored = BetterFit(persistenceService: try await service(stub, alice))
        await restored.initialLoad?.value
        XCTAssertEqual(restored.socialManager.getUserProfile().totalWorkouts, 1)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
    }

    func testSaveOnlyEmptyAndLegacyStagingCannotInventCredit() async throws {
        struct LegacyEnvelope: Encodable {
            let workout: Workout
            let draftScope: String
        }
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        try cloud.stage(Workout(name: "Edit", duration: 90, isCompleted: true), firstCredit: false)
        try cloud.stage(Workout(name: "Empty", isCompleted: true, tracksSets: true), firstCredit: true)
        let directory = root.appendingPathComponent("BetterFit/Pending/\(alice)")
        let raw = Workout(name: "Raw", duration: 90, isCompleted: true)
        let old = Workout(name: "Envelope", duration: 90, isCompleted: true)
        try JSONEncoder().encode(raw).write(to: directory.appendingPathComponent(raw.id.uuidString))
        try JSONEncoder().encode(LegacyEnvelope(workout: old, draftScope: "synthetic"))
            .write(to: directory.appendingPathComponent(old.id.uuidString))
        for _ in 0..<2 {
            let app = BetterFit(persistenceService: try await service(stub, alice))
            await app.initialLoad?.value
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 0)
            XCTAssertEqual(stub.rows("workouts").count, 4)
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        }
    }

    func testLegacyCreditDoesNotSuppressLocallyPendingWorkout() async throws {
        let stub = SupabaseStub()
        let historical = seedLegacyProfile(stub)
        let cloud = try await service(stub, alice)
        let pending = Workout(name: "Pending", duration: 90, isCompleted: true)
        try cloud.stage(pending)
        var journal = WorkoutProgressJournal(store: cloud)
        journal.record(pending)
        for _ in 0..<2 {
            let restored = BetterFit(persistenceService: try await service(stub, alice))
            await restored.initialLoad?.value
            XCTAssertEqual(Set(restored.getWorkoutHistory().map(\.id)), [historical.id, pending.id])
            XCTAssertEqual(restored.socialManager.getUserProfile().totalWorkouts, 41)
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        }
    }

    func testOnlyProvenLegacyPendingCreditClaimsUnknownRow() async throws {
        try await verifyMixedLegacyHistory(targetTotal: nil)
    }

    func testAttemptedLegacyCreditRetainsAmbiguousEvidence() async throws {
        try await verifyMixedLegacyHistory(targetTotal: 41)
    }

    private func verifyMixedLegacyHistory(targetTotal: Int?) async throws {
        // Pre-RPC candidate journal. Neither shipped beta wrote this file.
        struct LegacyEntry: Encodable {
            let date: Date
            var needsProfile = true
            var needsStreak = false
            var uploaded = true
            let targetTotal: Int?
        }
        let stub = SupabaseStub()
        let counted = seedLegacyProfile(stub)
        let pending = UUID()
        var row = try XCTUnwrap(stub.rows("workouts").first)
        row["id"] = pending.uuidString
        stub.insert(row, into: "workouts")
        let cloud = try await service(stub, alice)
        let file = try XCTUnwrap(cloud.progressFile)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let entry = LegacyEntry(date: counted.date, targetTotal: targetTotal)
        try JSONEncoder().encode([pending: entry]).write(to: file, options: .atomic)
        for _ in 0..<2 {
            let restored = BetterFit(persistenceService: try await service(stub, alice))
            await restored.initialLoad?.value
            XCTAssertEqual(Set(restored.getWorkoutHistory().map(\.id)), [counted.id, pending])
            let stored = try await cloud.getUserProfile()
            XCTAssertEqual(stored?.totalWorkouts, targetTotal == nil ? 41 : 40)
            XCTAssertEqual(FileManager.default.fileExists(atPath: file.path), targetTotal != nil)
            let rows = stub.rows("workouts")
            let historical = rows.first { $0["id"] as? String == counted.id.uuidString }
            XCTAssertTrue(historical?["profile_credited"] is NSNull)
            let candidate = rows.first { $0["id"] as? String == pending.uuidString }
            if targetTotal == nil {
                XCTAssertEqual(candidate?["profile_credited"] as? Bool, true)
            } else {
                XCTAssertTrue(candidate?["profile_credited"] is NSNull)
            }
        }
    }

    func testNewestFirstPendingBatchExtendsStreakAcrossRelaunch() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let calendar = Calendar.current
        // Keep the saved streak active regardless of the day the test runs.
        let sunday = try XCTUnwrap(calendar.nextDate(
            after: Date(), matching: DateComponents(hour: 12, weekday: 1), matchingPolicy: .nextTime
        ))
        let monday = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: sunday))
        let tuesday = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: sunday))
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 40))
        try await cloud.saveStreakData(currentStreak: 3, longestStreak: 8, lastWorkoutDate: sunday)
        let older = Workout(name: "Monday", date: monday, duration: 90, isCompleted: true)
        let newer = Workout(name: "Tuesday", date: tuesday, duration: 90, isCompleted: true)
        try cloud.stage(newer, firstCredit: true)
        try cloud.stage(older, firstCredit: true)

        // Exercise the startup ordering directly, independent of filesystem enumeration.
        let newestFirst = cloud.pendingCompletions().sorted { $0.workout.date > $1.workout.date }
        XCTAssertEqual(newestFirst.map(\.workout.id), [newer.id, older.id])
        XCTAssertEqual(BetterFit.pendingInReplayOrder(newestFirst).map(\.workout.id), [older.id, newer.id])

        for _ in 0..<2 {
            let app = BetterFit(persistenceService: try await service(stub, alice))
            await app.initialLoad?.value
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
            XCTAssertEqual(stub.rows("workouts").compactMap { $0["name"] as? String }, ["Monday", "Tuesday"])
            let saved = try await cloud.getStreakData()
            XCTAssertEqual(saved.currentStreak, 5)
            XCTAssertEqual(saved.longestStreak, 8)
            XCTAssertEqual(saved.lastWorkoutDate, tuesday)
            let profile = try await cloud.getUserProfile()
            XCTAssertEqual(profile?.totalWorkouts, 42)
            XCTAssertEqual(app.socialManager.getCurrentStreak(), 5)
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 42)
        }
    }
}
