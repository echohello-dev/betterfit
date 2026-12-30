import Foundation
import PostgREST
import Testing

@testable import BetterFit

struct WorkoutTrackingOriginTests {
    @Test func removingAllPlannedExercisesDoesNotTurnStrengthIntoCardio() throws {
        let betterFit = BetterFit()
        let exercise = Exercise(name: "Bench", equipmentRequired: .barbell, muscleGroups: [.chest])
        let planned = WorkoutExercise(exercise: exercise, sets: [ExerciseSet(reps: 8, weight: 60)])
        betterFit.startWorkout(Workout(name: "Strength", exercises: [planned]))
        var session = try #require(betterFit.getActiveWorkout())
        session.exercises.removeAll()
        betterFit.updateActiveWorkout(session)

        var finished = try #require(betterFit.getActiveWorkout())
        finished.duration = 90
        finished.isCompleted = true
        #expect(finished.tracksSets == true)
        #expect(!finished.earnsTrainingCredit)
    }

    @Test func remoteQuickAndLegacyRecordsKeepDistinctCredit() throws {
        let quick = Workout(name: "Quick workout", duration: 95, isCompleted: true, tracksSets: true)
        let legacy = Workout(name: "Quick workout", duration: 95, isCompleted: true)
        let userId = UUID()
        let records = [quick, legacy].map { SupabasePersistenceService.WorkoutRecord($0, userId: userId) }
        let data = try PostgrestClient.Configuration.jsonEncoder.encode(records)
        let rows = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(rows.first?["tracks_sets"] as? Bool == true)
        #expect(rows.last?["tracks_sets"] == nil)

        let history = try SupabasePersistenceService.decodeWorkouts(data)
        #expect(history.map(\.id) == [quick.id, legacy.id])
        #expect(history.map(\.earnsTrainingCredit) == [false, true])
        #expect(WeeklyTargetsSummary(workouts: history, now: quick.date.addingTimeInterval(1)).workoutsDone == 1)
    }
}
