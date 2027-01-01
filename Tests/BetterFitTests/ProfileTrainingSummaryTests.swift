import Foundation
import Testing
@testable import BetterFit

struct ProfileTrainingSummaryTests {
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        cal.firstWeekday = 2
        return cal
    }

    // Wednesday, 2026-12-30 12:00:00 UTC
    private let now = Date(timeIntervalSince1970: 1_798_632_000)

    @Test func freshUserHasHonestZeroStatsAndNoFakeHeatmap() {
        let summary = ProfileTrainingSummary(
            workouts: [],
            currentStreak: 0,
            longestStreak: 0,
            personalRecords: [],
            now: now,
            calendar: calendar
        )

        #expect(summary.totalWorkouts == 0)
        #expect(summary.totalVolumeKilograms == 0)
        #expect(summary.formattedVolume(in: .kg) == "0")
        #expect(summary.formattedVolume(in: .lbs) == "0")
        #expect(summary.weeklyWorkoutsCount == 0)
        #expect(summary.weeklyVolumeKilograms == 0)
        #expect(summary.weeklyVolumeK(in: .kg) == 0)
        #expect(summary.weeklyActiveMinutes == 0)
        #expect(summary.heatmapValues.count == ProfileTrainingSummary.heatmapDayCount)
        #expect(summary.heatmapValues.allSatisfy { $0 == 0 })
        #expect(!summary.hasHeatmapActivity)
        #expect(summary.topPersonalRecords.isEmpty)
        #expect(summary.earnedAchievementCount == 0)
        #expect(summary.achievements.count == 4)
        #expect(summary.achievements.allSatisfy { !$0.isEarned })
        #expect(summary.yearSummaryText == "0 workouts logged. Finish a session to start your year.")
        #expect(FrequentWorkoutEntry.from(workouts: [], now: now, calendar: calendar).isEmpty)
    }

    @Test func volumeCountsCompletedSetsOnlyAndIgnoresUnloggedOrInvalidSets() {
        let bench = Exercise(name: "Bench press", equipmentRequired: .barbell, muscleGroups: [.chest])
        let squat = Exercise(name: "Back squat", equipmentRequired: .barbell, muscleGroups: [.quads])
        let workout = Workout(
            name: "Upper A",
            exercises: [
                WorkoutExercise(exercise: bench, sets: [
                    ExerciseSet(reps: 8, weight: 60, isCompleted: true),
                    ExerciseSet(reps: 6, weight: 65, isCompleted: true),
                    ExerciseSet(reps: 10, weight: 100, isCompleted: false),
                    ExerciseSet(reps: 0, weight: 80, isCompleted: true),
                    ExerciseSet(reps: 8, weight: -20, isCompleted: true),
                    ExerciseSet(reps: 8, weight: .nan, isCompleted: true),
                    ExerciseSet(reps: 8, weight: .infinity, isCompleted: true)
                ]),
                WorkoutExercise(exercise: squat, sets: [
                    ExerciseSet(reps: 5, weight: 120, isCompleted: false)
                ])
            ],
            date: now,
            duration: 36 * 60,
            isCompleted: true
        )

        // Completed sets only: (8 * 60) + (6 * 65) = 870 kg
        #expect(workout.completedVolumeKilograms == 870)

        let summary = ProfileTrainingSummary(
            workouts: [workout],
            currentStreak: 1,
            longestStreak: 1,
            personalRecords: [BetterFit.PersonalRecordEntry(exerciseName: "Bench press", maxWeight: 65, date: now)],
            now: now,
            calendar: calendar
        )

        #expect(summary.totalVolumeKilograms == 870)
        #expect(summary.formattedVolume(in: .kg) == "870")
        #expect(summary.weeklyWorkoutsCount == 1)
        #expect(summary.weeklyVolumeKilograms == 870)
        #expect(summary.weeklyActiveMinutes == 36)
        #expect(summary.yearSummaryText == "1 workout logged. Keep the run going.")
        #expect(summary.hasHeatmapActivity)
        #expect(summary.heatmapValues.last == 1)
        #expect(summary.heatmapValues.dropLast().allSatisfy { $0 == 0 })
        #expect(summary.topPersonalRecords.first?.exerciseName == "Bench press")
    }

    @Test func workoutWithZeroCompletedSetsReportsZeroVolume() {
        let exercise = Exercise(name: "Goblet squat", equipmentRequired: .dumbbell, muscleGroups: [.quads])
        let unlogged = Workout(
            name: "Full Body Day",
            exercises: [
                WorkoutExercise(
                    exercise: exercise,
                    sets: [
                        ExerciseSet(reps: 10, weight: 20, isCompleted: false),
                        ExerciseSet(reps: 10, weight: 20, isCompleted: false)
                    ]
                )
            ],
            date: now,
            duration: 15 * 60,
            isCompleted: true
        )

        let summary = ProfileTrainingSummary(
            workouts: [unlogged],
            currentStreak: 1,
            longestStreak: 1,
            personalRecords: [],
            now: now,
            calendar: calendar
        )

        #expect(summary.totalVolumeKilograms == 0)
        #expect(summary.formattedVolume(in: .kg) == "0")
        #expect(summary.weeklyVolumeKilograms == 0)
        #expect(summary.weeklyActiveMinutes == 15)
    }

    @Test func benchMilestoneRequiresTheNamedLiftAndWeight() {
        func earned(_ name: String, _ kilograms: Double) -> Bool {
            let summary = ProfileTrainingSummary(
                workouts: [], currentStreak: 0, longestStreak: 0,
                personalRecords: [.init(exerciseName: name, maxWeight: kilograms, date: now)],
                now: now, calendar: calendar
            )
            return summary.achievements.contains { $0.title == "60 kg bench press" && $0.isEarned }
        }
        #expect(!earned("Bench-supported row", 90))
        #expect(!earned("Bench press", 59.5))
        #expect(earned("Barbell Bench Press", 60))
    }

    @Test(arguments: [0, 5, 6, 7])
    func onlySessionsDuringTheSixOClockHourCount(hour: Int) throws {
        let start = try #require(calendar.date(bySettingHour: hour, minute: 59, second: 0, of: now))
        let workouts = (0..<5).map { offset in
            Workout(name: "Morning", exercises: [], date: start.addingTimeInterval(-Double(offset) * 86400),
                    duration: 900, isCompleted: true)
        }
        let summary = ProfileTrainingSummary(
            workouts: workouts, currentStreak: 0, longestStreak: 0, personalRecords: [],
            now: now, calendar: calendar
        )
        let badge = try #require(summary.achievements.first { $0.id == "five-6am-sessions" })
        #expect(badge.isEarned == (hour == 6))
    }

    @Test func weeklyTotalsExcludePriorWeeksAndEvaluateAchievementsHonestly() throws {
        let lastWeek = try #require(calendar.date(byAdding: .day, value: -8, to: now))
        let earlyMorning = try #require(
            calendar.date(bySettingHour: 6, minute: 0, second: 0, of: now)
        )
        let bench = Exercise(name: "Bench press", equipmentRequired: .barbell, muscleGroups: [.chest])
        let heavySet = ExerciseSet(reps: 10, weight: 100, isCompleted: true)

        let thisWeekWorkout = Workout(
            name: "Push Day",
            exercises: [WorkoutExercise(exercise: bench, sets: [heavySet])],
            date: earlyMorning,
            duration: 45 * 60,
            isCompleted: true
        )
        let priorWeekWorkout = Workout(
            name: "Push Day",
            exercises: [WorkoutExercise(exercise: bench, sets: [heavySet, heavySet])],
            date: lastWeek,
            duration: 60 * 60,
            isCompleted: true
        )

        let summary = ProfileTrainingSummary(
            workouts: [thisWeekWorkout, priorWeekWorkout],
            currentStreak: 10,
            longestStreak: 12,
            personalRecords: [
                BetterFit.PersonalRecordEntry(exerciseName: "Bench press", maxWeight: 100, date: now)
            ],
            now: now,
            calendar: calendar
        )

        #expect(summary.totalWorkouts == 2)
        #expect(summary.totalVolumeKilograms == 3000)
        #expect(summary.formattedVolume(in: .kg) == "3k")
        #expect(summary.weeklyWorkoutsCount == 1)
        #expect(summary.weeklyVolumeKilograms == 1000)
        #expect(summary.weeklyActiveMinutes == 45)
        #expect(summary.earnedAchievementCount == 2)
        #expect(summary.achievements.first(where: { $0.id == "ten-in-a-row" })?.isEarned == true)
        #expect(summary.achievements.first(where: { $0.id == "bench-press-60kg" })?.isEarned == true)
        #expect(summary.achievements.first(where: { $0.id == "five-6am-sessions" })?.isEarned == false)
        #expect(summary.achievements.first(where: { $0.id == "100k-lb-month" })?.isEarned == false)
        #expect(summary.yearSummaryText == "2 workouts logged. Keep the run going.")
    }

    @Test func guestHistoryIsSeparateFromDemoAndSurvivesReopening() async throws {
        let demoName = "test.demo.\(UUID())"
        let guestName = "test.guest.\(UUID())"
        let demoDefaults = try #require(UserDefaults(suiteName: demoName))
        let guestDefaults = try #require(UserDefaults(suiteName: guestName))
        defer {
            demoDefaults.removePersistentDomain(forName: demoName)
            guestDefaults.removePersistentDomain(forName: guestName)
        }
        let demo = LocalPersistenceService(userDefaults: demoDefaults)
        let guest = LocalPersistenceService(userDefaults: guestDefaults)
        let squat = Exercise(name: "Squat", equipmentRequired: .bodyweight, muscleGroups: [.quads])
        let movement = WorkoutExercise(exercise: squat, sets: [ExerciseSet(reps: 8, weight: 0, isCompleted: true)])
        try await demo.saveWorkout(Workout(name: "Push A", exercises: [movement], date: now, isCompleted: true))
        let fresh = try await guest.getWorkouts()
        #expect(FrequentWorkoutEntry.from(workouts: fresh).isEmpty)
        #expect(fresh.isEmpty)

        let workout = Workout(name: "Guest session", exercises: [movement], date: now, isCompleted: true)
        try await guest.saveWorkout(workout)
        let reopened = try #require(UserDefaults(suiteName: guestName))
        let history = try await LocalPersistenceService(userDefaults: reopened).getWorkouts()
        let entries = FrequentWorkoutEntry.from(workouts: history)
        #expect(entries.map(\.name) == ["Guest session"])
        let summary = ProfileTrainingSummary(
            workouts: history, currentStreak: 1, longestStreak: 1, personalRecords: [], now: now, calendar: calendar
        )
        #expect(summary.totalWorkouts == 1)
        let demoHistory = try await demo.getWorkouts()
        #expect(demoHistory.map(\.name) == ["Push A"])
    }

    @Test func frequentWorkoutsAggregateRealHistoryByCountAndRecency() throws {
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        let threeDaysAgo = try #require(calendar.date(byAdding: .day, value: -3, to: now))
        let squat = Exercise(name: "Bodyweight squat", equipmentRequired: .bodyweight, muscleGroups: [.quads])
        let exercise = WorkoutExercise(
            exercise: squat,
            sets: [ExerciseSet(reps: 12, weight: 0, isCompleted: true)]
        )

        let workouts = [
            Workout(name: "Full Body Day", exercises: [exercise], date: threeDaysAgo, isCompleted: true),
            Workout(name: "full body day ", exercises: [exercise], date: now, isCompleted: true),
            Workout(name: "Upper Day", exercises: [exercise], date: yesterday, isCompleted: true),
            Workout(name: "Empty Day", exercises: [], date: now, isCompleted: true)
        ]

        let entries = FrequentWorkoutEntry.from(workouts: workouts, now: now, calendar: calendar)

        #expect(entries.count == 2)
        #expect(entries[0].name == "full body day")
        #expect(entries[0].count == 2)
        #expect(entries[0].lastWorkout.date == now)
        #expect(entries[0].metaText == "Done 2 times · today")
        #expect(entries[1].name == "Upper Day")
        #expect(entries[1].count == 1)
        #expect(entries[1].metaText == "Done once · yesterday")
    }
}
