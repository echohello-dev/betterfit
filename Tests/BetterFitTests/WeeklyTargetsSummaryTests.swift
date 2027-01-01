import Foundation
import Testing

@testable import BetterFit

struct WeeklyTargetsSummaryTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private let bench = Exercise(
        name: "Bench Press",
        equipmentRequired: .barbell,
        muscleGroups: [.chest, .triceps]
    )
    private let squat = Exercise(
        name: "Back Squat",
        equipmentRequired: .barbell,
        muscleGroups: [.quads, .glutes]
    )

    // Wednesday 2026-06-10 12:00 UTC (ISO week starts Monday 2026-06-08)
    private func wednesdayNoon() throws -> Date {
        let components = DateComponents(year: 2026, month: 6, day: 10, hour: 12)
        return try #require(utcCalendar.date(from: components))
    }

    @Test func zeroSetStrengthSessionExcludedFromWeeklyTargetsAndDayCompletion() throws {
        let now = try wednesdayNoon()
        let untouched = Workout(
            name: "Legs A",
            exercises: [
                WorkoutExercise(
                    exercise: squat,
                    sets: [
                        ExerciseSet(reps: 5, weight: 100, isCompleted: false),
                        ExerciseSet(reps: 5, weight: 100, isCompleted: false)
                    ]
                )
            ],
            date: now,
            duration: 180,
            isCompleted: true
        )

        let summary = WeeklyTargetsSummary(
            workouts: [untouched],
            plannedWorkoutsThisWeek: 4,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 0)
        #expect(summary.workoutsTarget == 4)
        #expect(summary.weekVolumeKilograms == 0)
        #expect(summary.weekDurationSeconds == 0)
        #expect(!summary.hasLoadData)
        #expect(!summary.hasDurationData)
        #expect(!summary.isDayCompleted(now))
        #expect(!summary.isPlanDayCompleted(date: now, markedCompleted: false))
    }

    @Test func partialStrengthSessionCreditsOnlyCompletedVolumeAndCompletesDay() throws {
        let now = try wednesdayNoon()
        let partial = Workout(
            name: "Upper Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [
                        ExerciseSet(reps: 8, weight: 60, isCompleted: true),
                        ExerciseSet(reps: 8, weight: 60, isCompleted: false),
                        ExerciseSet(reps: 8, weight: 60, isCompleted: false)
                    ]
                ),
                WorkoutExercise(
                    exercise: squat,
                    sets: [
                        ExerciseSet(reps: 5, weight: 100, isCompleted: false),
                        ExerciseSet(reps: 5, weight: 100, isCompleted: false)
                    ]
                )
            ],
            date: now,
            duration: 1200,
            isCompleted: true
        )

        let summary = WeeklyTargetsSummary(
            workouts: [partial],
            plannedWorkoutsThisWeek: 4,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 1)
        #expect(summary.weekVolumeKilograms == 480)
        #expect(summary.weekDurationSeconds == 1200)
        #expect(summary.hasLoadData)
        #expect(summary.hasDurationData)
        #expect(summary.isDayCompleted(now))
        #expect(summary.isPlanDayCompleted(date: now, markedCompleted: false))
    }

    @Test func nonSetModalityCountsTowardWeeklyTargetsDurationAndDayCompletion() throws {
        let now = try wednesdayNoon()
        let run = Workout(
            name: "Morning Run",
            exercises: [],
            date: now,
            duration: 1800,
            isCompleted: true
        )

        let summary = WeeklyTargetsSummary(
            workouts: [run],
            plannedWorkoutsThisWeek: 3,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 1)
        #expect(summary.weekVolumeKilograms == 0)
        #expect(summary.weekDurationSeconds == 1800)
        #expect(!summary.hasLoadData)
        #expect(summary.hasDurationData)
        #expect(summary.isDayCompleted(now))
        #expect(summary.isPlanDayCompleted(date: now, markedCompleted: false))
    }

    @Test func trailingAveragesExcludeZeroSetSessionsAndUnloggedSets() throws {
        let now = try wednesdayNoon()
        let lastWeek = try #require(utcCalendar.date(byAdding: .day, value: -7, to: now))
        let twoWeeksAgo = try #require(utcCalendar.date(byAdding: .day, value: -14, to: now))
        let threeWeeksAgo = try #require(utcCalendar.date(byAdding: .day, value: -21, to: now))
        let fourWeeksAgo = try #require(utcCalendar.date(byAdding: .day, value: -28, to: now))

        func partialSession(on date: Date) -> Workout {
            Workout(
                name: "Push",
                exercises: [
                    WorkoutExercise(
                        exercise: bench,
                        sets: [
                            ExerciseSet(reps: 10, weight: 50, isCompleted: true),
                            ExerciseSet(reps: 10, weight: 50, isCompleted: false)
                        ]
                    )
                ],
                date: date,
                duration: 1800,
                isCompleted: true
            )
        }

        func unloggedSession(on date: Date) -> Workout {
            Workout(
                name: "Untouched",
                exercises: [
                    WorkoutExercise(
                        exercise: squat,
                        sets: [ExerciseSet(reps: 5, weight: 120, isCompleted: false)]
                    )
                ],
                date: date.addingTimeInterval(3600),
                duration: 600,
                isCompleted: true
            )
        }

        let workouts = [lastWeek, twoWeeksAgo, threeWeeksAgo, fourWeeksAgo].flatMap {
            [partialSession(on: $0), unloggedSession(on: $0)]
        }

        let summary = WeeklyTargetsSummary(
            workouts: workouts,
            plannedWorkoutsThisWeek: 0,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 0)
        // 4 credited sessions over 4 trailing weeks -> average 1 (not 2).
        #expect(summary.workoutsTarget == 1)
        // 4 * 500 kg / 4 weeks = 500 kg (unlogged sets excluded).
        #expect(summary.trailingAverageVolumeKilograms == 500)
        // 4 * 1800 s / 4 weeks = 1800 s (unlogged session duration excluded).
        #expect(summary.trailingAverageDurationSeconds == 1800)
    }

    @Test func emptyQuickWorkoutExcludedFromWeeklyTargetsAndDayCompletion() throws {
        let now = try wednesdayNoon()
        let emptyQuick = Workout(
            name: "Quick workout",
            exercises: [],
            date: now,
            duration: 120,
            isCompleted: true,
            tracksSets: true
        )

        let summary = WeeklyTargetsSummary(
            workouts: [emptyQuick],
            plannedWorkoutsThisWeek: 4,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 0)
        #expect(summary.weekVolumeKilograms == 0)
        #expect(summary.weekDurationSeconds == 0)
        #expect(!summary.hasLoadData)
        #expect(!summary.hasDurationData)
        #expect(!summary.isDayCompleted(now))
        #expect(!summary.isPlanDayCompleted(date: now, markedCompleted: false))
    }

    @Test func trainingOnScheduledRestDayCountsForWeekWithoutCompletingRestDay() throws {
        let now = try wednesdayNoon()
        let quickSession = Workout(
            name: "Quick workout",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [ExerciseSet(reps: 8, weight: 60, isCompleted: true)]
                )
            ],
            date: now,
            duration: 900,
            isCompleted: true,
            tracksSets: true
        )

        let summary = WeeklyTargetsSummary(
            workouts: [quickSession],
            plannedWorkoutsThisWeek: 4,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 1)
        #expect(summary.weekVolumeKilograms == 480)
        #expect(summary.weekDurationSeconds == 900)
        #expect(summary.isDayCompleted(now))
        #expect(!summary.isPlanDayCompleted(date: now, markedCompleted: false, isRest: true))
        #expect(!summary.isPlanDayCompleted(date: now, markedCompleted: true, isRest: true))
        #expect(summary.isPlanDayCompleted(date: now, markedCompleted: false, isRest: false))
    }

    @Test func futureWorkoutsDoNotCountInCurrentWeekOrDayCompletion() throws {
        let now = try wednesdayNoon()
        let tomorrow = try #require(utcCalendar.date(byAdding: .day, value: 1, to: now))
        let futureWorkout = Workout(
            name: "Scheduled Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [ExerciseSet(reps: 8, weight: 60, isCompleted: true)]
                )
            ],
            date: tomorrow,
            duration: 1800,
            isCompleted: true
        )

        let summary = WeeklyTargetsSummary(
            workouts: [futureWorkout],
            plannedWorkoutsThisWeek: 4,
            now: now,
            calendar: utcCalendar
        )

        #expect(summary.workoutsDone == 0)
        #expect(!summary.isDayCompleted(tomorrow))
        #expect(summary.isPlanDayCompleted(date: tomorrow, markedCompleted: true))
    }
}
