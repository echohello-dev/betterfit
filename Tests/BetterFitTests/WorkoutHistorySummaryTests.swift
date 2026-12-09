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
            Workout(name: "Push", date: now),
            Workout(name: "Pull", date: yesterday.addingTimeInterval(3600)),
            Workout(name: "Legs", date: yesterday),
            Workout(name: "Full body", date: twoDaysAgo),
            Workout(name: "Later", date: now.addingTimeInterval(3600))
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
            Workout(name: "Pull", date: yesterday),
            Workout(name: "Legs", date: twoDaysAgo)
        ]
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: now))

        #expect(WorkoutHistorySummary(workouts: workouts, now: now, calendar: calendar).streak == 2)
        #expect(WorkoutHistorySummary(workouts: workouts, now: tomorrow, calendar: calendar).streak == 0)
    }
}
