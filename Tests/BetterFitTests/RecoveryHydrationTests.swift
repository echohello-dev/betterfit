import Foundation
import XCTest

@testable import BetterFit

final class RecoveryHydrationTests: XCTestCase {
    @MainActor
    func testDelayedStartupRecoveryPreservesBaselineAndBothFinishesAfterRelaunch() async throws {
        let baseline = BodyMapRecovery(regions: [.shoulders: .slightlyFatigued])
        let store = SuspendedRecoveryPersistence(baseline: baseline)
        let timeout = unblockAfterTimeout(store)
        defer { timeout.cancel() }
        let app = BetterFit(persistenceService: store)
        guard await store.snapshotStarted.stream.first(where: { _ in true }) != nil else {
            XCTFail("Startup should request recovery")
            return
        }

        let chest = logged(.chest)
        XCTAssertTrue(app.completeWorkout(chest, saveToHealthKit: false))
        XCTAssertEqual(app.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        let provisionalWrites = await store.recoveryWriteCount
        XCTAssertEqual(provisionalWrites, 0, "A provisional map must not overwrite the startup baseline")
        await store.releaseSnapshot()
        await app.initialLoad?.value
        let firstWrite = await store.recoveryWrites.stream.first(where: { _ in true })
        XCTAssertEqual(firstWrite?.regions[.shoulders], .slightlyFatigued)
        XCTAssertEqual(firstWrite?.regions[.chest], .fatigued)
        let firstWorkout = await store.workoutWrites.stream.first(where: { _ in true })
        XCTAssertEqual(firstWorkout, chest.id)

        let back = logged(.back)
        XCTAssertTrue(app.completeWorkout(back, saveToHealthKit: false))
        let secondWrite = await store.recoveryWrites.stream.first(where: { $0.regions[.back] != nil })
        XCTAssertNotNil(secondWrite)
        let secondWorkout = await store.workoutWrites.stream.first(where: { $0 == back.id })
        XCTAssertEqual(secondWorkout, back.id)
        let relaunched = BetterFit(persistenceService: store)
        await relaunched.initialLoad?.value
        for instance in [app, relaunched] {
            XCTAssertEqual(instance.bodyMapManager.getRecoveryStatus(for: .shoulders), .slightlyFatigued)
            XCTAssertEqual(instance.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued,
                           "Buffered activity must be applied once, without omission or duplicate fatigue")
            XCTAssertEqual(instance.bodyMapManager.getRecoveryStatus(for: .back), .fatigued)
            XCTAssertEqual(Set(instance.getWorkoutHistory().map(\.id)), [chest.id, back.id])
        }
    }

    @MainActor
    func testMissingOrFailedBaselineKeepsBufferedActivityOnce() async throws {
        for failedRead in [false, true] {
            let store = SuspendedRecoveryPersistence(baseline: nil, failedRead: failedRead)
            let timeout = unblockAfterTimeout(store)
            defer { timeout.cancel() }
            let app = BetterFit(persistenceService: store)
            guard await store.snapshotStarted.stream.first(where: { _ in true }) != nil else {
                XCTFail("Startup should request recovery")
                return
            }
            XCTAssertTrue(app.completeWorkout(logged(.chest), saveToHealthKit: false))
            await store.releaseSnapshot()
            await app.initialLoad?.value
            let saved = await store.recoveryWrites.stream.first(where: { _ in true })
            XCTAssertEqual(saved?.regions[.chest], .fatigued)
            XCTAssertEqual(app.bodyMapManager.getRecoveryStatus(for: .chest), .fatigued)
        }
    }

    func testFinishingRestorationTwiceDoesNotReplayActivityAgain() {
        let manager = BodyMapManager()
        manager.beginRestoration()
        manager.recordWorkout(logged(.chest))
        let baseline = BodyMapRecovery(regions: [.shoulders: .slightlyFatigued])
        manager.finishRestoration(baseline)
        manager.finishRestoration(baseline)
        XCTAssertEqual(manager.getRecoveryStatus(for: .chest), .fatigued)
        XCTAssertEqual(manager.getRecoveryStatus(for: .shoulders), .slightlyFatigued)
    }

    private func logged(_ muscle: MuscleGroup) -> Workout {
        Workout(name: "Synthetic", exercises: [WorkoutExercise(
            exercise: Exercise(name: "Synthetic", equipmentRequired: .dumbbell, muscleGroups: [muscle]),
            sets: [ExerciseSet(reps: 8, weight: 10, isCompleted: true)])], isCompleted: true)
    }

    private func unblockAfterTimeout(_ store: SuspendedRecoveryPersistence) -> Task<Void, Never> {
        Task {
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            await store.releaseSnapshot()
            store.snapshotStarted.continuation.finish()
            store.recoveryWrites.continuation.finish()
            store.workoutWrites.continuation.finish()
        }
    }
}

private actor SuspendedRecoveryPersistence: PersistenceProtocol {
    nonisolated let snapshotStarted = AsyncStream<Void>.makeStream()
    nonisolated let recoveryWrites = AsyncStream<BodyMapRecovery>.makeStream()
    nonisolated let workoutWrites = AsyncStream<UUID>.makeStream()
    private var gate: CheckedContinuation<Void, Never>?
    private var holdsSnapshot = true
    private let failedRead: Bool
    private var recovery: BodyMapRecovery?
    private var workouts: [UUID: Workout] = [:]
    private(set) var recoveryWriteCount = 0

    init(baseline: BodyMapRecovery?, failedRead: Bool = false) {
        recovery = baseline
        self.failedRead = failedRead
    }

    func releaseSnapshot() {
        gate?.resume()
        gate = nil
    }

    func getBodyMapRecovery() async throws -> BodyMapRecovery? {
        let snapshot = recovery
        if holdsSnapshot {
            holdsSnapshot = false
            await withCheckedContinuation {
                gate = $0
                snapshotStarted.continuation.yield(())
            }
        }
        if failedRead { throw URLError(.notConnectedToInternet) }
        return snapshot
    }

    func saveBodyMapRecovery(_ recovery: BodyMapRecovery) {
        self.recovery = recovery
        recoveryWriteCount += 1
        recoveryWrites.continuation.yield(recovery)
    }

    func saveWorkout(_ workout: Workout) {
        workouts[workout.id] = workout
        workoutWrites.continuation.yield(workout.id)
    }

    func getWorkouts() -> [Workout] { Array(workouts.values) }
    func getWorkouts(from startDate: Date, to endDate: Date) -> [Workout] { Array(workouts.values) }
    func deleteWorkout(_ workoutId: UUID) { workouts[workoutId] = nil }
    func saveTemplate(_ template: WorkoutTemplate) {}
    func getTemplates() -> [WorkoutTemplate] { [] }
    func deleteTemplate(_ templateId: UUID) {}
    func savePlan(_ plan: TrainingPlan) {}
    func getActivePlan() -> TrainingPlan? { nil }
    func getPlans() -> [TrainingPlan] { [] }
    func deletePlan(_ planId: UUID) {}
    func saveUserProfile(_ profile: UserProfile) {}
    func getUserProfile() -> UserProfile? { nil }
    func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) {}
    func getStreakData() -> (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) { (0, 0, nil) }
    func clearAllData() {
        workouts = [:]
        recovery = nil
    }
}
