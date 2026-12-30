import Foundation
import Testing

@testable import BetterFit

/// Finishing a workout only earns credit for what was logged.
struct UnloggedFinishTests {
    private func exercise(_ name: String, _ group: MuscleGroup, logged: Bool) -> WorkoutExercise {
        WorkoutExercise(
            exercise: Exercise(name: name, equipmentRequired: .barbell, muscleGroups: [group]),
            sets: [ExerciseSet(reps: 8, weight: 60, isCompleted: logged)]
        )
    }

    @Test func finishingWithNoLoggedSetsKeepsTheRecordButGivesNoCredit() throws {
        let suiteName = "betterfit.tests.unlogged.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))

        betterFit.completeWorkout(
            Workout(
                name: "Untouched",
                exercises: [exercise("Bench Press", .chest, logged: false)],
                isCompleted: true
            ),
            saveToHealthKit: false
        )

        let relaunched = BetterFit(
            persistenceService: LocalPersistenceService(userDefaults: defaults))
        for instance in [betterFit, relaunched] {
            #expect(instance.getWorkoutHistory().map(\.name) == ["Untouched"])
            #expect(instance.socialManager.getCurrentStreak() == 0)
            #expect(instance.socialManager.getUserProfile().totalWorkouts == 0)
        }
        #expect(betterFit.bodyMapManager.getRecoveryStatus(for: .chest) == .recovered)
    }

    @Test func partialFinishCreditsRecoveryOnlyForLoggedExercises() {
        var map = BodyMapRecovery()
        map.recordWorkout(
            Workout(
                name: "Partial",
                exercises: [
                    exercise("Bench Press", .chest, logged: true),
                    exercise("Back Squat", .quads, logged: false),
                ]
            )
        )

        #expect(map.regions[.chest] == .fatigued)
        #expect(map.regions[.legs] == nil)
    }

    @Test func historySummaryLeavesUnloggedSessionsOutOfStreakAndWeek() {
        let now = Date()
        let summary = WorkoutHistorySummary(
            workouts: [
                Workout(
                    name: "Untouched",
                    exercises: [exercise("Bench Press", .chest, logged: false)],
                    date: now
                )
            ],
            now: now
        )

        #expect(summary.streak == 0)
        #expect(summary.weekCount == 0)
        #expect(summary.recent.map(\.name) == ["Untouched"])
    }
}
