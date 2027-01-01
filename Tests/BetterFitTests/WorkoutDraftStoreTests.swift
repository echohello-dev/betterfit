import Foundation
import Testing

import BetterFit

struct WorkoutDraftStoreTests {
    @Test func ownerScopeRejectsBothDirectionsOfAuthenticationTransition() {
        let userID = UUID()
        #expect(WorkoutDraftStore.ownerScope(isGuest: true, userID: nil, usesLocalPersistence: true) == "guest")
        #expect(WorkoutDraftStore.ownerScope(isGuest: false, userID: userID, usesLocalPersistence: false)
            == userID.uuidString)
        #expect(WorkoutDraftStore.ownerScope(isGuest: true, userID: userID, usesLocalPersistence: false) == nil)
        #expect(WorkoutDraftStore.ownerScope(isGuest: false, userID: userID, usesLocalPersistence: true) == nil)
        #expect(WorkoutDraftStore.ownerScope(isGuest: false, userID: nil, usesLocalPersistence: false) == nil)
    }

    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func draft() -> WorkoutDraft {
        let exercise = Exercise(name: "Press", equipmentRequired: .dumbbell, muscleGroups: [.chest])
        let entry = WorkoutExercise(exercise: exercise, sets: [
            ExerciseSet(reps: 8, weight: 20, isCompleted: true),
            ExerciseSet(reps: 11, weight: 22.5)
        ])
        return WorkoutDraft(
            workout: Workout(name: "Session", exercises: [entry]), setIndex: 1,
            restDeadline: Date(timeIntervalSince1970: 2_000_000_000)
        )
    }

    @Test func checkpointSurvivesRecreatingStoreAndPreservesIdentityAndConfirmedValues() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let value = draft()
        try WorkoutDraftStore(directory: path, scope: "normal:guest").save(value)
        let loaded = try WorkoutDraftStore(directory: path, scope: "normal:guest").load()
        let restored = try #require(loaded)
        #expect(restored == value)
        #expect(restored.workout.exercises[0].sets[0].isCompleted)
        #expect(!restored.workout.exercises[0].sets[1].isCompleted)
        #expect(restored.workout.exercises[0].sets[1].reps == 11)
        #expect(restored.workout.exercises[0].sets[1].weight == 22.5)
    }

    @Test func scopesCannotReadOrClearEachOthersCheckpoints() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let scopes = ["normal:guest", "normal:account-a", "normal:account-b", "demo:guest", "ui-test:one:guest"]
        let original = draft()
        let owner = WorkoutDraftStore(directory: path, scope: scopes[0])
        try owner.save(original)
        for scope in scopes.dropFirst() {
            let other = WorkoutDraftStore(directory: path, scope: scope)
            #expect(try other.load() == nil)
            try other.clear()
            #expect(try owner.load() == original)
        }
    }

    @Test func laterCheckpointsReplaceProgressAndClearIsIdempotent() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let store = WorkoutDraftStore(directory: path, scope: "guest")
        var value = draft()
        try store.save(value)
        value.workout.exercises[0].sets[1].isCompleted = true
        value.setIndex = 2
        try store.save(value)
        #expect(try store.load() == value)
        #expect(try FileManager.default.contentsOfDirectory(atPath: path.path).count == 1)
        try store.clear()
        try store.clear()
        #expect(try store.load() == nil)
    }

    @Test func rejectedCheckpointDoesNotReplaceLastGoodProgress() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let store = WorkoutDraftStore(directory: path, scope: "guest")
        let original = draft()
        try store.save(original)
        var invalid = original
        invalid.workout.isCompleted = true
        #expect(throws: WorkoutDraftStore.StoreError.self) { try store.save(invalid) }
        invalid = original
        invalid.workout.exercises[0].sets[0].weight = Double(Int.max)
        #expect(throws: WorkoutDraftStore.StoreError.self) { try store.save(invalid) }
        #expect(try store.load() == original)
    }

    @Test func corruptFileThrowsInsteadOfInventingProgress() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let store = WorkoutDraftStore(directory: path, scope: "guest")
        try store.save(draft())
        let files = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil)
        let file = try #require(files.first)
        try Data("broken".utf8).write(to: file)
        #expect(throws: (any Error).self) { try store.load() }
    }

    @Test func savedWorkoutIsNotRestoredAfterTerminationBeforeDraftRemoval() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let value = draft()
        try WorkoutDraftStore(directory: path, scope: "guest").save(value)
        let relaunched = WorkoutDraftStore(directory: path, scope: "guest")
        #expect(try relaunched.load(completedWorkoutIDs: [UUID()]) == value)
        #expect(try relaunched.load(completedWorkoutIDs: [value.workout.id]) == nil)
        #expect(try relaunched.load() == nil)
    }

    @Test func copiedCheckpointCannotBeRestoredUnderAnotherAccount() throws {
        let path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let owner = WorkoutDraftStore(directory: path, scope: "account-a")
        let other = WorkoutDraftStore(directory: path, scope: "account-b")
        try owner.save(draft())
        let originalFiles = try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil)
        let originalFile = try #require(originalFiles.first)
        let bytes = try Data(contentsOf: originalFile)
        try other.save(draft())
        let otherFile = try #require(FileManager.default.contentsOfDirectory(
            at: path, includingPropertiesForKeys: nil
        ).first { $0 != originalFile })
        try bytes.write(to: otherFile)
        #expect(throws: WorkoutDraftStore.StoreError.self) { try other.load() }
    }
}
