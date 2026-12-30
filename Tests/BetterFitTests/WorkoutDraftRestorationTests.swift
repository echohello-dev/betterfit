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
