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

    func testCompletionStagesBeforeReturningAndRefusesFailedWrite() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub, alice)
        let app = BetterFit(persistenceService: cloud)
        await app.initialLoad?.value
        let workout = Workout(name: "Session")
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
