import Foundation
import Testing
@testable import BetterFit

struct WorkoutHistorySummaryTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_767_268_800)

    @Test func countsCalendarDaysAndIgnoresFutureWorkouts() throws {
        let today = calendar.startOfDay(for: now)
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let twoDaysAgo = try #require(calendar.date(byAdding: .day, value: -2, to: today))
        let workouts = [
            session("Push", date: now),
            session("Pull", date: yesterday.addingTimeInterval(3600)),
            session("Legs", date: yesterday),
            session("Full body", date: twoDaysAgo),
            session("Later", date: now.addingTimeInterval(3600))
        ]

        let summary = WorkoutHistorySummary(workouts: workouts, now: now, calendar: calendar)

        #expect(summary.streak == 3)
        #expect(summary.recent.map(\.name) == ["Push", "Pull", "Legs"])
        #expect(summary.week.count == 7)
        #expect(summary.week.map(\.count) == [0, 0, 0, 0, 1, 2, 1])
        #expect(summary.weekCount == 4)
    }

    @Test func keepsYesterdaysStreakAndClearsItAfterAMissedDay() throws {
        let today = calendar.startOfDay(for: now)
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let twoDaysAgo = try #require(calendar.date(byAdding: .day, value: -2, to: today))
        let workouts = [
            session("Pull", date: yesterday),
            session("Legs", date: twoDaysAgo)
        ]
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: now))

        #expect(WorkoutHistorySummary(workouts: workouts, now: now, calendar: calendar).streak == 2)
        #expect(WorkoutHistorySummary(workouts: workouts, now: tomorrow, calendar: calendar).streak == 0)
    }

    private func session(_ name: String, date: Date) -> Workout {
        Workout(
            name: name,
            exercises: [
                WorkoutExercise(
                    exercise: Exercise(
                        name: "Squat", equipmentRequired: .barbell, muscleGroups: [.quads]),
                    sets: [ExerciseSet(reps: 5, isCompleted: true)]
                )
            ],
            date: date
        )
    }
}
