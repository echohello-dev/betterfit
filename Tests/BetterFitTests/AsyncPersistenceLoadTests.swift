import Foundation
import Testing

@testable import BetterFit

struct AsyncPersistenceLoadTests {
    private enum StubError: Error {
        case profileReadFailed
        case streakReadFailed
    }

    @Test(arguments: [true, false])
    func restoresHistoryAndStreakDespiteProfileFailure(hasSavedStreak: Bool) async throws {
        let bench = Exercise(
            name: "Bench Press",
            equipmentRequired: .barbell,
            muscleGroups: [.chest]
        )
        let savedWorkout = Workout(
            name: "Remote Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [ExerciseSet(reps: 8, weight: 60, isCompleted: true)]
                )
            ],
            date: Date(),
            duration: 1800,
            isCompleted: true
        )
        let persistence = FailingProfilePersistenceService(workouts: [savedWorkout], hasSavedStreak: hasSavedStreak)

        let (notifications, continuation) = AsyncStream<ObjectIdentifier>.makeStream()
        let token = NotificationCenter.default.addObserver(
            forName: BetterFit.historyDidChangeNotification,
            object: nil,
            queue: nil
        ) { notification in
            guard let source = notification.object as? BetterFit else { return }
            continuation.yield(ObjectIdentifier(source))
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            continuation.finish()
        }
        defer {
            timeout.cancel()
            NotificationCenter.default.removeObserver(token)
            continuation.finish()
        }

        let betterFit = BetterFit(persistenceService: persistence)
        let received = await notifications.first { $0 == ObjectIdentifier(betterFit) }
        try #require(received != nil, "Timed out waiting for history notification after profile failure")

        #expect(betterFit.getWorkoutHistory().map(\.id) == [savedWorkout.id])
        #expect(betterFit.socialManager.getCurrentStreak() == (hasSavedStreak ? 2 : 1))
        #expect(betterFit.socialManager.getLongestStreak() == (hasSavedStreak ? 20 : 1))
    }

    private final class FailingProfilePersistenceService: PersistenceProtocol {
        private let workouts: [Workout]

        private let hasSavedStreak: Bool

        init(workouts: [Workout], hasSavedStreak: Bool) {
            self.hasSavedStreak = hasSavedStreak
            self.workouts = workouts
        }

        func saveWorkout(_ workout: Workout) async throws {}
        func getWorkouts() async throws -> [Workout] { workouts }
        func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] { workouts }
        func deleteWorkout(_ workoutId: UUID) async throws {}
        func saveTemplate(_ template: WorkoutTemplate) async throws {}
        func getTemplates() async throws -> [WorkoutTemplate] { [] }
        func deleteTemplate(_ templateId: UUID) async throws {}
        func savePlan(_ plan: TrainingPlan) async throws {}
        func getActivePlan() async throws -> TrainingPlan? { nil }
        func getPlans() async throws -> [TrainingPlan] { [] }
        func deletePlan(_ planId: UUID) async throws {}
        func saveUserProfile(_ profile: UserProfile) async throws {}
        func getUserProfile() async throws -> UserProfile? { throw StubError.profileReadFailed }
        func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {}
        func getBodyMapRecovery() async throws -> BodyMapRecovery? { nil }
        func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) async throws {}
        func getStreakData() async throws -> (
            currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?
        ) {
            guard hasSavedStreak else { throw StubError.streakReadFailed }
            return (2, 20, workouts.first?.date)
        }
        func clearAllData() async throws {}
    }
}
