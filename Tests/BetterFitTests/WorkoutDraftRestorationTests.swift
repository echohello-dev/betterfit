import Foundation
import XCTest

@testable import BetterFit

final class WorkoutDraftRestorationTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let owner = UUID()
    private var scope: String { "normal:\(owner.uuidString)" }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private var store: WorkoutDraftStore {
        WorkoutDraftStore(directory: root.appendingPathComponent("drafts"), scope: scope)
    }

    private var draft: WorkoutDraft {
        WorkoutDraft(workout: Workout(name: "Synthetic session", exercises: [
            WorkoutExercise(
                exercise: Exercise(name: "Press", equipmentRequired: .dumbbell, muscleGroups: [.chest]),
                sets: [ExerciseSet(reps: 8, weight: 20, isCompleted: true), ExerciseSet(reps: 13, weight: 22.5)])
        ]), setIndex: 1)
    }

    private func service(_ stub: SupabaseStub, userID: UUID? = nil) async throws -> SupabasePersistenceService {
        SupabasePersistenceService(
            supabaseClient: try await stub.client(userID: userID ?? owner), storageRoot: root)
    }

    private func restore(_ cloud: SupabasePersistenceService) async throws -> WorkoutDraft? {
        try await store.loadForRestoration(
            localCompletedWorkoutIDs: { try cloud.locallyCompletedWorkoutIDs(for: self.owner, draftScope: self.scope) },
            allowOfflineResume: true, fetchHistory: { try await cloud.getWorkouts() })
    }

    func testDisconnectedUnfinishedWorkoutResumesWithLoggedSetsAndConfirmedEdits() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let saved = draft
        try store.save(saved)
        stub.disconnect("workouts")

        let restored = try await restore(cloud)

        XCTAssertEqual(restored, saved)
        XCTAssertTrue(try XCTUnwrap(restored).workout.exercises[0].sets[0].isCompleted)
        XCTAssertEqual(restored?.workout.exercises[0].sets[1].reps, 13)
        XCTAssertEqual(try store.load(), saved)
        XCTAssertTrue(stub.rows("workouts").isEmpty)
    }

    func testUploadedCompletionCannotResumeOfflineBeforeCheckpointCleanup() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let saved = draft
        try store.save(saved)
        var completed = saved.workout
        completed.isCompleted = true
        try cloud.stage(completed, workoutDraftScope: scope)
        try await cloud.upload(completed)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        let accountDirectory = root.appendingPathComponent("BetterFit/Pending/\(owner)")
        let files = try FileManager.default.contentsOfDirectory(at: accountDirectory, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1, "Retain only the outstanding draft's UUID, not its workout payload")
        XCTAssertEqual(try JSONDecoder().decode(UUID.self, from: Data(contentsOf: XCTUnwrap(files.first))), completed.id)

        stub.disconnect("workouts")
        let relaunched = try await service(stub)
        var fetched = false
        let restored = try await store.loadForRestoration(
            localCompletedWorkoutIDs: {
                try relaunched.locallyCompletedWorkoutIDs(for: self.owner, draftScope: self.scope)
            }, allowOfflineResume: true,
            fetchHistory: { fetched = true; return try await relaunched.getWorkouts() })
        XCTAssertNil(restored)
        XCTAssertFalse(fetched)
        XCTAssertNil(try store.load())
        XCTAssertEqual(stub.rows("workouts").count, 1)

        // The same owner/root still resumes a genuinely unfinished ID while
        // the previous completion marker awaits acknowledgement.
        let unfinishedControl = draft
        try store.save(unfinishedControl)
        let resumedControl = try await restore(relaunched)
        XCTAssertEqual(resumedControl, unfinishedControl)
        try store.clear()
        try relaunched.acknowledgeWorkoutDraftCleared(for: owner, draftScope: scope)
        XCTAssertTrue(try relaunched.locallyCompletedWorkoutIDs(for: owner, draftScope: scope).isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: accountDirectory.path).isEmpty)
    }
}

// MARK: - Completion recovery

extension WorkoutDraftRestorationTests {
    func testStagedEditRetainsSingleRecoveryAcrossRejectedRetry() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        var logged = draft.workout
        logged.isCompleted = true
        logged.tracksSets = true
        var empty = logged
        empty.exercises[0].sets[0].isCompleted = false
        try await cloud.saveWorkout(empty)
        stub.useLegacySchema(true)
        func finish(_ app: BetterFit) async throws {
            let previous = stub.finishedWrites
            XCTAssertTrue(app.completeWorkout(logged, saveToHealthKit: false, workoutDraftScope: scope))
            for _ in 0..<200 {
                if stub.finishedWrites > previous { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTAssertGreaterThan(stub.finishedWrites, previous)
            XCTAssertEqual(app.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        }
        let first = BetterFit(persistenceService: cloud)
        await first.initialLoad?.value
        try await finish(first)
        XCTAssertEqual(cloud.pendingWorkouts().map(\.id), [logged.id])
        let retry = BetterFit(persistenceService: try await service(stub))
        await retry.initialLoad?.value
        XCTAssertEqual(retry.getWorkoutHistory().first?.completedSetCount, 1)
        XCTAssertEqual(logged.completionAction(in: retry.getWorkoutHistory()), .saveOnly)
        XCTAssertEqual(retry.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        XCTAssertEqual(retry.socialManager.getUserProfile().totalWorkouts, 0)
        stub.useLegacySchema(false)
        try await finish(retry)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        let next = BetterFit(persistenceService: try await service(stub))
        await next.initialLoad?.value
        XCTAssertEqual(next.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        XCTAssertEqual(next.socialManager.getUserProfile().totalWorkouts, 1)
        XCTAssertEqual(WeeklyTargetsSummary(workouts: next.getWorkoutHistory()).workoutsDone, 1)
    }

    @MainActor
    func testNewestFirstPendingBatchExtendsStreakAcrossBothDays() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let calendar = Calendar.current
        let middle = calendar.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        let baseline = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: middle))
        let latest = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: middle))
        try await cloud.saveUserProfile(UserProfile(
            username: "Synthetic", currentStreak: 3, longestStreak: 8, totalWorkouts: 40))
        try await cloud.saveStreakData(currentStreak: 3, longestStreak: 8, lastWorkoutDate: baseline)

        func stage(_ name: String, date: Date) throws {
            var workout = draft.workout
            workout.name = name
            workout.date = date
            workout.isCompleted = true
            workout.tracksSets = true
            try cloud.stage(workout, workoutDraftScope: scope, firstCredit: true)
        }
        try stage("Newer", date: latest)
        try stage("Older", date: middle)

        // Exercise reversed input independently of the filesystem's enumeration order.
        let reversed = cloud.pendingCompletions().sorted { $0.workout.date > $1.workout.date }
        let batch = reversed.map(\.workout)
        XCTAssertEqual(batch.map(\.date), [latest, middle])
        XCTAssertEqual(BetterFit.pendingInReplayOrder(reversed).map(\.workout.date), [middle, latest])

        for launch in 0..<3 {
            if launch == 1 {
                for workout in batch {
                    try cloud.stage(workout, workoutDraftScope: scope, firstCredit: false)
                }
            }
            let app = BetterFit(persistenceService: try await service(stub))
            await app.initialLoad?.value
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
            XCTAssertEqual(Set(app.getWorkoutHistory().map(\.id)), Set(batch.map(\.id)))
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 42)
            XCTAssertEqual(app.socialManager.getCurrentStreak(), 5)
            XCTAssertEqual(app.socialManager.getLongestStreak(), 8)
            XCTAssertEqual(app.socialManager.getLastWorkoutDate(), latest)
            let saved = try await cloud.getStreakData()
            XCTAssertEqual(saved.currentStreak, 5)
            XCTAssertEqual(saved.longestStreak, 8)
            XCTAssertEqual(saved.lastWorkoutDate, latest)
            let profile = try await cloud.getUserProfile()
            XCTAssertEqual(profile?.totalWorkouts, 42)
            XCTAssertEqual(stub.rows("workouts").compactMap { $0["name"] as? String }, ["Older", "Newer"])
        }
    }

    @MainActor
    func testOlderScopedUploadCannotRewindAnotherDevicesStreak() async throws {
        let stub = SupabaseStub()
        let first = try await service(stub)
        let second = SupabasePersistenceService(
            supabaseClient: try await stub.client(userID: owner),
            storageRoot: root.appendingPathComponent("second"))
        // Anchor the middle day to today so startup does not expire the saved streak.
        let calendar = Calendar.current
        let middle = calendar.startOfDay(for: Date()).addingTimeInterval(3600 * 12)
        let earlier = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: middle))
        let later = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: middle))
        func finish(_ date: Date) -> Workout {
            var workout = draft.workout
            workout.date = date
            workout.isCompleted = true
            workout.tracksSets = true
            return workout
        }
        let offline = finish(earlier)
        try first.stage(offline, workoutDraftScope: scope, firstCredit: true)
        try await second.saveWorkout(finish(middle))
        try await second.saveUserProfile(UserProfile(
            username: "Synthetic", currentStreak: 3, longestStreak: 8, totalWorkouts: 40))
        try await second.saveStreakData(currentStreak: 3, longestStreak: 8, lastWorkoutDate: middle)

        func check(_ app: BetterFit, date: Date, current: Int, total: Int) async throws {
            let saved = try await second.getStreakData()
            let profile = try await second.getUserProfile()
            XCTAssertEqual(saved.lastWorkoutDate, date)
            XCTAssertEqual(saved.currentStreak, current)
            XCTAssertEqual(saved.longestStreak, 8)
            XCTAssertEqual(profile?.totalWorkouts, total)
            XCTAssertEqual(app.socialManager.getLastWorkoutDate(), date)
            XCTAssertEqual(app.socialManager.getCurrentStreak(), current)
            XCTAssertEqual(app.socialManager.getLongestStreak(), 8)
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, total)
        }
        let retry = BetterFit(persistenceService: first)
        await retry.initialLoad?.value
        try await check(retry, date: middle, current: 3, total: 41)
        let resumed = BetterFit(persistenceService: try await service(stub))
        await resumed.initialLoad?.value
        try await check(resumed, date: middle, current: 3, total: 41)
        XCTAssertTrue(resumed.completeWorkout(offline, saveToHealthKit: false, workoutDraftScope: scope))
        XCTAssertTrue(resumed.completeWorkout(finish(later), saveToHealthKit: false, workoutDraftScope: scope))
        for _ in 0..<200 {
            if stub.finishedWrites >= 2 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        try await check(resumed, date: later, current: 4, total: 42)
        let relaunched = BetterFit(persistenceService: try await service(stub))
        await relaunched.initialLoad?.value
        try await check(relaunched, date: later, current: 4, total: 42)
    }

    @MainActor
    func testStagedCreditSurvivesExitBeforeJournalWrite() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 4))
        try await cloud.saveStreakData(currentStreak: 0, longestStreak: 8, lastWorkoutDate: nil)
        var workout = draft.workout
        workout.isCompleted = true
        workout.tracksSets = true

        // Stop immediately after staging, before completion can update the journal.
        try cloud.stage(workout, workoutDraftScope: scope, firstCredit: true)
        workout.name = "Before sync"
        try cloud.stage(workout, workoutDraftScope: scope, firstCredit: false)
        try cloud.acknowledgeWorkoutDraftCleared(for: owner, draftScope: scope)
        XCTAssertNil(cloud.pendingCompletions().first?.draftScope)
        XCTAssertEqual(cloud.pendingCompletions().first?.firstCredit, true)
        for accepted in [false, true, true] {
            stub.useLegacySchema(!accepted)
            let app = BetterFit(persistenceService: try await service(stub))
            await app.initialLoad?.value
            XCTAssertEqual(app.getWorkoutHistory().map(\.id), [workout.id])
            XCTAssertEqual(cloud.pendingWorkouts().count, accepted ? 0 : 1)
            let profile = try await cloud.getUserProfile()
            XCTAssertEqual(profile?.totalWorkouts, accepted ? 5 : 4)
        }

        workout.name = "Edited"
        try cloud.stage(workout, workoutDraftScope: scope)
        let relaunched = BetterFit(persistenceService: try await service(stub))
        await relaunched.initialLoad?.value
        XCTAssertEqual(relaunched.getWorkoutHistory().map(\.name), ["Edited"])
        let profile = try await cloud.getUserProfile()
        XCTAssertEqual(profile?.totalWorkouts, 5)
    }

    func testRejectedWorkoutCreditsRemoteProgressOnlyAfterSuccessfulRetry() async throws {
        let stub = SupabaseStub()
        stub.useLegacySchema(true)
        let cloud = try await service(stub)
        try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 4))
        try await cloud.saveStreakData(currentStreak: 0, longestStreak: 8, lastWorkoutDate: nil)
        var workout = draft.workout
        workout.isCompleted = true
        workout.tracksSets = true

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
            XCTAssertTrue(app.completeWorkout(workout, saveToHealthKit: false, workoutDraftScope: scope))
            for _ in 0..<200 {
                if !stub.rows("body_map_recovery").isEmpty { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            try await checkRemote(accepted: false)
        }
        for accepted in [false, true, true] {
            stub.useLegacySchema(!accepted)
            let app = BetterFit(persistenceService: try await service(stub))
            await app.initialLoad?.value
            XCTAssertEqual(app.getWorkoutHistory().map(\.id), [workout.id])
            try await checkRemote(accepted: accepted)
        }
    }

    func testAcceptedUploadReconcilesCreditAfterOfflineRestartOnlyForOwner() async throws {
        let stub = SupabaseStub()
        let saved = draft
        try store.save(saved)
        do {
            let cloud = try await service(stub)
            try await cloud.saveUserProfile(UserProfile(username: "Synthetic", totalWorkouts: 4))
            try await cloud.saveStreakData(currentStreak: 0, longestStreak: 8, lastWorkoutDate: nil)
            stub.disconnect("user_profiles", "streak_data")
            let app = BetterFit(persistenceService: cloud)
            await app.initialLoad?.value
            var completed = saved.workout
            completed.isCompleted = true
            XCTAssertTrue(app.completeWorkout(completed, saveToHealthKit: false, workoutDraftScope: scope))
            for _ in 0..<200 {
                if cloud.pendingWorkouts().isEmpty && !stub.rows("body_map_recovery").isEmpty { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTAssertEqual(stub.rows("workouts").count, 1)
            XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        }

        stub.disconnect("workouts", "user_profiles", "streak_data")
        let offline = try await service(stub)
        let journal = try XCTUnwrap(offline.progressFile)
        XCTAssertTrue(FileManager.default.fileExists(atPath: journal.path))
        let resumed = try await restore(offline)
        XCTAssertNil(resumed)
        XCTAssertNil(try store.load())
        stub.disconnect()
        let other = BetterFit(persistenceService: try await service(stub, userID: UUID()))
        await other.initialLoad?.value
        XCTAssertTrue(other.getWorkoutHistory().isEmpty)
        XCTAssertEqual(other.socialManager.getUserProfile().totalWorkouts, 0)
        XCTAssertEqual(other.socialManager.getCurrentStreak(), 0)

        XCTAssertTrue(FileManager.default.fileExists(atPath: journal.path))
        for _ in 0..<2 {
            let app = BetterFit(persistenceService: try await service(stub))
            await app.initialLoad?.value
            let history = app.getWorkoutHistory()
            XCTAssertEqual(history.map(\.id), [saved.workout.id])
            XCTAssertEqual(WeeklyTargetsSummary(workouts: history, now: saved.workout.date).workoutsDone, 1)
            XCTAssertEqual(app.socialManager.getUserProfile().totalWorkouts, 5)
            XCTAssertEqual(app.socialManager.getCurrentStreak(), 1)
            XCTAssertEqual(app.socialManager.getLongestStreak(), 8)
            XCTAssertFalse(FileManager.default.fileExists(atPath: journal.path))
        }
    }

    func testAcknowledgementBeforeUploadPreventsRecreatingCompletionMarker() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        var completed = draft.workout
        completed.isCompleted = true
        try cloud.stage(completed, workoutDraftScope: scope)
        try store.save(WorkoutDraft(workout: Workout(id: completed.id, name: "Unfinished")))
        try store.clear()
        try cloud.acknowledgeWorkoutDraftCleared(for: owner, draftScope: scope)
        try await cloud.upload(completed)
        XCTAssertTrue(cloud.pendingWorkouts().isEmpty)
        XCTAssertTrue(try cloud.locallyCompletedWorkoutIDs(for: owner, draftScope: scope).isEmpty)
    }

    func testCompletionDuringRemoteRequestIsRecheckedBeforeOfflineResume() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let saved = draft
        try store.save(saved)
        var completed = saved.workout
        completed.isCompleted = true
        let restored = try await store.loadForRestoration(
            localCompletedWorkoutIDs: { try cloud.locallyCompletedWorkoutIDs(for: self.owner, draftScope: self.scope) },
            allowOfflineResume: true, fetchHistory: {
                try cloud.stage(completed, workoutDraftScope: self.scope)
                try await cloud.upload(completed)
                throw URLError(.networkConnectionLost)
            })
        XCTAssertNil(restored)
        XCTAssertNil(try store.load())
    }

    func testCompletionEvidenceCannotCrossAccountsOrDraftScopes() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        var completed = draft.workout
        completed.isCompleted = true
        try cloud.stage(completed, workoutDraftScope: scope)
        try await cloud.upload(completed)
        let otherID = UUID()
        let other = try await service(stub, userID: otherID)
        let saved = draft
        try store.save(saved)
        let otherScope = "normal:\(otherID.uuidString)"
        let otherStore = WorkoutDraftStore(directory: root.appendingPathComponent("drafts"), scope: otherScope)
        let otherDraft = try await otherStore.loadForRestoration(
            localCompletedWorkoutIDs: { try other.locallyCompletedWorkoutIDs(for: otherID, draftScope: otherScope) },
            allowOfflineResume: true, fetchHistory: { throw URLError(.notConnectedToInternet) })
        XCTAssertNil(otherDraft)
        XCTAssertEqual(try store.load(), saved)
        XCTAssertTrue(try other.locallyCompletedWorkoutIDs(for: otherID, draftScope: scope).isEmpty)
        XCTAssertThrowsError(try cloud.locallyCompletedWorkoutIDs(for: otherID, draftScope: scope))
        XCTAssertThrowsError(try cloud.acknowledgeWorkoutDraftCleared(for: otherID, draftScope: scope))
        try cloud.acknowledgeWorkoutDraftCleared(for: owner, draftScope: "demo:account")
        XCTAssertTrue(try cloud.locallyCompletedWorkoutIDs(for: owner, draftScope: "demo:account").isEmpty)
        XCTAssertEqual(try cloud.locallyCompletedWorkoutIDs(for: owner, draftScope: scope), [completed.id])
    }

    func testCorruptDraftDoesNotFallBackToOfflineResume() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        try store.save(draft)
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("drafts"), includingPropertiesForKeys: nil).first)
        try Data("corrupt".utf8).write(to: file)
        stub.disconnect("workouts")
        do {
            _ = try await restore(cloud)
            XCTFail("Corrupt local data must not resume")
        } catch {
            XCTAssertTrue(error is DecodingError)
        }
        XCTAssertEqual(try Data(contentsOf: file), Data("corrupt".utf8))
    }

    func testServerErrorAndCancellationDoNotFallBackToOfflineResume() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let saved = draft
        try store.save(saved)
        stub.fail("workouts")
        do {
            _ = try await restore(cloud)
            XCTFail("A server error is not an offline transport failure")
        } catch {}
        do {
            _ = try await store.loadForRestoration(
                localCompletedWorkoutIDs: { [] }, allowOfflineResume: true,
                fetchHistory: { throw URLError(.cancelled) })
            XCTFail("A cancelled request must not resume")
        } catch {}
        XCTAssertEqual(try store.load(), saved)
    }

    func testLegacyPendingWorkoutStillUploadsWithoutRetainingPayload() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        var completed = draft.workout
        completed.isCompleted = true
        let directory = root.appendingPathComponent("BetterFit/Pending/\(owner)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(completed).write(to: directory.appendingPathComponent(completed.id.uuidString))
        XCTAssertEqual(cloud.pendingWorkouts(), [completed])
        try await cloud.upload(completed)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    func testUnreadablePendingUploadBlocksOnlyAnExistingDraft() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let directory = root.appendingPathComponent("BetterFit/Pending/\(owner)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(UUID().uuidString)
        let bytes = Data("unreadable".utf8)
        try bytes.write(to: file)
        stub.disconnect("workouts")

        let absent = try await restore(cloud)
        XCTAssertNil(absent)
        let saved = draft
        try store.save(saved)
        do {
            _ = try await restore(cloud)
            XCTFail("Cannot resume without readable completion evidence")
        } catch {
            XCTAssertTrue(error is DecodingError)
        }
        XCTAssertEqual(try store.load(), saved)

        try store.clear()
        try cloud.acknowledgeWorkoutDraftCleared(for: owner, draftScope: scope)
        let discarded = try await restore(cloud)
        XCTAssertNil(discarded)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testCorruptCompletionEvidenceBlocksOfflineResumeWithoutDiscardingDraft() async throws {
        let stub = SupabaseStub()
        let cloud = try await service(stub)
        let saved = draft
        try store.save(saved)
        var completed = saved.workout
        completed.isCompleted = true
        try cloud.stage(completed, workoutDraftScope: scope)
        try await cloud.upload(completed)
        let marker = try XCTUnwrap(FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent("BetterFit/Pending/\(owner)"), includingPropertiesForKeys: nil).first)
        try Data("corrupt".utf8).write(to: marker)
        stub.disconnect("workouts")
        do {
            _ = try await restore(cloud)
            XCTFail("Invalid local evidence must not permit replay")
        } catch {
            XCTAssertTrue(error is DecodingError)
        }
        XCTAssertEqual(try store.load(), saved)
    }

    func testTaskCancellationDuringHistoryRequestKeepsDraftWithoutResuming() async throws {
        let saved = draft
        try store.save(saved)
        let task = Task {
            try await self.store.loadForRestoration(
                localCompletedWorkoutIDs: { [] }, allowOfflineResume: true,
                fetchHistory: {
                    withUnsafeCurrentTask { $0?.cancel() }
                    throw URLError(.notConnectedToInternet)
                })
        }
        do {
            _ = try await task.value
            XCTFail("Cancellation must suppress offline resume")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(try store.load(), saved)
    }
}
