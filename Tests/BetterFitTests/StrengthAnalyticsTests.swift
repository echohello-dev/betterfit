import Foundation
import Testing

@testable import BetterFit

// MARK: - Fixtures

enum StrengthFixtures {
    static let bench = Exercise(
        name: "Bench Press", equipmentRequired: .barbell, muscleGroups: [.chest, .triceps]
    )
    static let squat = Exercise(
        name: "Back Squat", equipmentRequired: .barbell, muscleGroups: [.quads, .glutes]
    )
    static let pullUp = Exercise(
        name: "Pull-ups", equipmentRequired: .bodyweight, muscleGroups: [.lats, .biceps]
    )

    static func set(_ reps: Int, _ weight: Double?, completed: Bool = true) -> ExerciseSet {
        ExerciseSet(reps: reps, weight: weight, isCompleted: completed)
    }

    static func session(
        _ name: String,
        _ exercise: Exercise,
        sets: [ExerciseSet],
        date: Date = Date(timeIntervalSince1970: 1_000)
    ) -> Workout {
        Workout(
            name: name,
            exercises: [WorkoutExercise(exercise: exercise, sets: sets)],
            date: date,
            isCompleted: true
        )
    }

    static func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }
}

// MARK: - Estimated One Rep Max

struct EstimatedOneRepMaxTests {

    @Test func epleyFormulaMatchesTheStandardEstimate() {
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: 100, reps: 5) == 100 * (1 + 5 / 30.0))
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: 60, reps: 10) == 60 * (1 + 10 / 30.0))
        #expect(abs(StrengthAnalytics.estimatedOneRepMax(weightKg: 140, reps: 3) - 154) < 0.0001)
    }

    @Test func singleRepIsAlreadyAOneRepMax() {
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: 142.5, reps: 1) == 142.5)
    }

    @Test(arguments: [0, -1, -12])
    func nonPositiveRepsReturnZero(reps: Int) {
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: 100, reps: reps) == 0)
    }

    @Test(arguments: [0.0, -45.0, Double.nan, Double.infinity, -Double.infinity])
    func unusableWeightsReturnZero(weightKg: Double) {
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: weightKg, reps: 5) == 0)
    }

    @Test func extremeRepCountsAreCappedInsteadOfExtrapolated() {
        let capped = StrengthAnalytics.estimatedOneRepMax(
            weightKg: 60, reps: StrengthAnalytics.maxEstimatedReps
        )
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: 60, reps: 100) == capped)
        #expect(StrengthAnalytics.estimatedOneRepMax(weightKg: 60, reps: 500) == capped)
        #expect(capped == 60 * (1 + Double(StrengthAnalytics.maxEstimatedReps) / 30.0))
    }

    @Test func estimateGrowsWithRepsAndWithLoad() {
        #expect(
            StrengthAnalytics.estimatedOneRepMax(weightKg: 100, reps: 8)
                > StrengthAnalytics.estimatedOneRepMax(weightKg: 100, reps: 3)
        )
        #expect(
            StrengthAnalytics.estimatedOneRepMax(weightKg: 120, reps: 5)
                > StrengthAnalytics.estimatedOneRepMax(weightKg: 100, reps: 5)
        )
    }
}

// MARK: - Personal Records

struct PersonalRecordTests {

    @Test func personalRecordsUseCompletedSetsOnly() {
        let workout = StrengthFixtures.session(
            "Push",
            StrengthFixtures.bench,
            sets: [
                StrengthFixtures.set(5, 100),
                StrengthFixtures.set(3, 140, completed: false)
            ]
        )

        let records = StrengthAnalytics.personalRecords(from: [workout])

        #expect(records.count == 1)
        #expect(records.first?.id == "bench press")
        #expect(records.first?.exerciseName == "Bench Press")
        #expect(records.first?.heaviestWeightKg == 100)
        #expect(records.first?.bestRepsAtHeaviest == 5)
        #expect(records.first?.bestSingleSetVolumeKg == 500)
        #expect(records.first?.bestEstimated1RMKg == 100 * (1 + 5 / 30.0))
    }

    @Test func personalRecordsTrackTheBestOfEveryKind() {
        let first = StrengthFixtures.session(
            "Push A", StrengthFixtures.bench, sets: [StrengthFixtures.set(10, 80)]
        )
        let second = StrengthFixtures.session(
            "Push B",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(1, 120), StrengthFixtures.set(8, 105)],
            date: Date(timeIntervalSince1970: 2_000)
        )

        let record = StrengthAnalytics.personalRecords(from: [first, second]).first

        #expect(record?.heaviestWeightKg == 120)
        #expect(record?.bestRepsAtHeaviest == 1)
        // 8 × 105 beats 10 × 80 and the single heavy rep.
        #expect(record?.bestSingleSetVolumeKg == 840)
        #expect(record?.bestEstimated1RMKg == 105 * (1 + 8 / 30.0))
        #expect(record?.achievedDate == Date(timeIntervalSince1970: 2_000))
    }

    @Test func bodyweightAndInvalidSetsNeverProduceARecord() {
        let workout = StrengthFixtures.session(
            "Pull",
            StrengthFixtures.pullUp,
            sets: [
                StrengthFixtures.set(12, nil),
                StrengthFixtures.set(8, 0),
                StrengthFixtures.set(8, .nan),
                StrengthFixtures.set(0, 90)
            ]
        )

        #expect(StrengthAnalytics.personalRecords(from: [workout]).isEmpty)
    }

    @Test func personalRecordsSortByBestEstimatedOneRepMax() {
        let workout = Workout(
            name: "Full body",
            exercises: [
                WorkoutExercise(
                    exercise: StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 80)]
                ),
                WorkoutExercise(
                    exercise: StrengthFixtures.squat, sets: [StrengthFixtures.set(5, 140)]
                )
            ],
            isCompleted: true
        )

        let records = StrengthAnalytics.personalRecords(from: [workout])

        #expect(records.map(\.id) == ["back squat", "bench press"])
        #expect((records.first?.bestEstimated1RMKg ?? 0) > (records.last?.bestEstimated1RMKg ?? 0))
    }

    @Test func exerciseNamesCollapseCaseInsensitively() {
        let workout = Workout(
            name: "Push",
            exercises: [
                WorkoutExercise(
                    exercise: Exercise(
                        name: "bench press", equipmentRequired: .barbell, muscleGroups: [.chest]
                    ),
                    sets: [StrengthFixtures.set(5, 90)]
                ),
                WorkoutExercise(
                    exercise: StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)]
                )
            ],
            isCompleted: true
        )

        let records = StrengthAnalytics.personalRecords(from: [workout])

        #expect(records.count == 1)
        #expect(records.first?.heaviestWeightKg == 100)
    }
}

// MARK: - Detected Workout PRs

struct DetectedWorkoutPRTests {
    private let prior = StrengthFixtures.session(
        "Push", StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)]
    )
    private let current = StrengthFixtures.session(
        "Push",
        StrengthFixtures.bench,
        sets: [StrengthFixtures.set(5, 110)],
        date: Date(timeIntervalSince1970: 2_000)
    )

    @Test func newPRsCompareAgainstPriorHistory() {
        let detected = StrengthAnalytics.detectNewPRs(in: current, against: [prior])

        #expect(detected.count == 3)
        #expect(detected.map(\.kind) == [.estimatedOneRepMax, .heaviestWeight, .setVolume])
        #expect(detected.allSatisfy { $0.exerciseName == "Bench Press" })
        #expect(detected[0].previousBestKg == 100 * (1 + 5 / 30.0))
        #expect(detected[1].previousBestKg == 100)
        #expect(detected[2].previousBestKg == 500)
        #expect(detected[1].newValueKg == 110)
        #expect(detected[2].newValueKg == 550)
    }

    @Test func matchingOrWeakerSetsAreNotPRs() {
        let workout = StrengthFixtures.session(
            "Push",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, 100), StrengthFixtures.set(5, 90)],
            date: Date(timeIntervalSince1970: 2_000)
        )

        #expect(StrengthAnalytics.detectNewPRs(in: workout, against: [prior]).isEmpty)
    }

    @Test func firstTimeLiftsReportARecordWithoutAPreviousBest() {
        let detected = StrengthAnalytics.detectNewPRs(in: prior, against: [])

        #expect(detected.count == 3)
        #expect(detected.allSatisfy { $0.previousBestKg == nil })
    }

    @Test func theWorkoutItselfIsExcludedFromPriorHistory() {
        // Prior history already holds the finished workout; only the older session may
        // set the bar, otherwise the session would compete against itself.
        let detected = StrengthAnalytics.detectNewPRs(in: current, against: [prior, current])

        #expect(detected.count == 3)
        #expect(detected[0].previousBestKg == 100 * (1 + 5 / 30.0))
        #expect(detected[1].previousBestKg == 100)
        #expect(detected[2].previousBestKg == 500)
    }

    @Test func unloggedSetsInTheNewWorkoutAreIgnored() {
        let workout = StrengthFixtures.session(
            "Push", StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 180, completed: false)]
        )

        #expect(StrengthAnalytics.detectNewPRs(in: workout, against: []).isEmpty)
    }

    @Test func detectionIsDeterministic() {
        let workout = Workout(
            name: "Full body",
            exercises: [
                WorkoutExercise(
                    exercise: StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)]
                ),
                WorkoutExercise(
                    exercise: StrengthFixtures.squat, sets: [StrengthFixtures.set(5, 140)]
                )
            ],
            isCompleted: true
        )

        let first = StrengthAnalytics.detectNewPRs(in: workout, against: [])
        let second = StrengthAnalytics.detectNewPRs(in: workout, against: [])

        #expect(first == second)
    }
}

// MARK: - One Rep Max Progression

struct OneRepMaxProgressionTests {

    @Test func progressionIsSortedOldestFirstAndTracksTheBestSetPerSession() {
        let older = StrengthFixtures.session(
            "Push A",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, 90), StrengthFixtures.set(5, 80)]
        )
        let newer = StrengthFixtures.session(
            "Push B",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, 100)],
            date: Date(timeIntervalSince1970: 2_000)
        )

        let points = StrengthAnalytics.oneRepMaxProgression(for: "Bench Press", in: [newer, older])

        #expect(points.count == 2)
        #expect(points.map(\.date) == [
            Date(timeIntervalSince1970: 1_000), Date(timeIntervalSince1970: 2_000)
        ])
        #expect(points.first?.bestWeightKg == 90)
        #expect(points.first?.reps == 5)
        #expect(points.first?.estimated1RMKg == 90 * (1 + 5 / 30.0))
        #expect(points.last?.estimated1RMKg == 100 * (1 + 5 / 30.0))
    }

    @Test func progressionIgnoresOtherExercisesAndUnloggedSets() {
        let workout = Workout(
            name: "Full body",
            exercises: [
                WorkoutExercise(
                    exercise: StrengthFixtures.bench,
                    sets: [StrengthFixtures.set(5, 100, completed: false)]
                ),
                WorkoutExercise(
                    exercise: StrengthFixtures.squat, sets: [StrengthFixtures.set(5, 140)]
                )
            ],
            isCompleted: true
        )

        #expect(StrengthAnalytics.oneRepMaxProgression(for: "Bench Press", in: [workout]).isEmpty)
        #expect(StrengthAnalytics.oneRepMaxProgression(for: "bench press", in: [workout]).isEmpty)
        #expect(StrengthAnalytics.oneRepMaxProgression(for: "Back Squat", in: [workout]).count == 1)
        #expect(StrengthAnalytics.oneRepMaxProgression(for: "   ", in: [workout]).isEmpty)
    }

    @Test func sessionsSharingADateCollapseToTheirBestPoint() {
        let date = Date(timeIntervalSince1970: 5_000)
        let morning = StrengthFixtures.session(
            "Push AM", StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 90)], date: date
        )
        let evening = StrengthFixtures.session(
            "Push PM", StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)], date: date
        )

        let points = StrengthAnalytics.oneRepMaxProgression(
            for: "Bench Press", in: [morning, evening]
        )

        #expect(points.count == 1)
        #expect(points.first?.bestWeightKg == 100)
        #expect(Set(points.map(\.id)).count == points.count)
    }
}

// MARK: - Weekly Volume Trend

struct WeeklyVolumeTrendTests {
    private let calendar = StrengthFixtures.utcCalendar()
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private var currentWeek: Date {
        calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now))
            ?? calendar.startOfDay(for: now)
    }

    private func weeksAgo(_ weeks: Int) -> Date {
        calendar.date(byAdding: .day, value: -7 * weeks, to: currentWeek) ?? currentWeek
    }

    @Test func weeklyVolumeTrendBucketsEightWeeksOldestFirst() {
        let thisWeek = StrengthFixtures.session(
            "Push", StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)], date: currentWeek
        )
        let lastWeek = StrengthFixtures.session(
            "Legs",
            StrengthFixtures.squat,
            sets: [StrengthFixtures.set(5, 140), StrengthFixtures.set(5, 140)],
            date: weeksAgo(1)
        )
        let unlogged = StrengthFixtures.session(
            "Planned",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, 100, completed: false)],
            date: weeksAgo(3)
        )
        let future = StrengthFixtures.session(
            "Future",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, 100)],
            date: now.addingTimeInterval(3 * 86_400)
        )

        let trend = StrengthAnalytics.weeklyVolumeTrend(
            from: [thisWeek, lastWeek, unlogged, future],
            weeks: 8,
            now: now,
            calendar: calendar
        )

        #expect(trend.count == 8)
        #expect(trend.map(\.weekStart) == trend.map(\.weekStart).sorted())
        #expect(trend.last?.weekStart == currentWeek)
        #expect(trend.last?.volumeKg == 500)
        #expect(trend.last?.sessionCount == 1)
        #expect(trend[6].weekStart == weeksAgo(1))
        #expect(trend[6].volumeKg == 1400)
        #expect(trend[6].sessionCount == 1)
        #expect(trend[4].weekStart == weeksAgo(3))
        #expect(trend[4].volumeKg == 0)
        #expect(trend[4].sessionCount == 0)
        #expect(trend.allSatisfy { !$0.label.isEmpty })
        #expect(Set(trend.map(\.label)).count == trend.count)
        // The future session falls outside every bucket.
        #expect(trend.reduce(0) { $0 + $1.volumeKg } == 1900)
    }

    @Test func weeklyVolumeTrendHonoursTheRequestedWeekCount() {
        #expect(
            StrengthAnalytics.weeklyVolumeTrend(from: [], weeks: 3, now: now, calendar: calendar).count == 3
        )
        #expect(
            StrengthAnalytics.weeklyVolumeTrend(from: [], weeks: 0, now: now, calendar: calendar).isEmpty
        )
        #expect(
            StrengthAnalytics.weeklyVolumeTrend(from: [], weeks: 8, now: now, calendar: calendar)
                .allSatisfy { $0.volumeKg == 0 && $0.sessionCount == 0 }
        )
    }
}

// MARK: - Strength Score

struct StrengthScoreTests {
    private let now = Date()
    private let calendar = Calendar.current

    private func daysAgo(_ days: Int) -> Date {
        calendar.date(byAdding: .day, value: -days, to: now) ?? now
    }

    private func benchSession(weight: Double, date: Date) -> Workout {
        StrengthFixtures.session(
            "Push",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, weight), StrengthFixtures.set(5, weight)],
            date: date
        )
    }

    @Test func strengthScoreIsZeroWithoutCompletedSets() {
        let empty = StrengthAnalytics.strengthScore(from: [], now: now)

        #expect(empty.overallScore == 0)
        #expect(empty.weeklyDelta == 0)
        #expect(empty.byRegion.isEmpty)
        #expect(empty.trainedExerciseCount == 0)
        #expect(empty == StrengthScoreSummary.empty)
    }

    @Test func plannedButUnloggedSessionsDoNotScore() {
        let workout = StrengthFixtures.session(
            "Push", StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100, completed: false)]
        )

        #expect(StrengthAnalytics.strengthScore(from: [workout], now: now) == .empty)
    }

    @Test func strengthScoreReportsTrainedRegionsAndExercises() {
        let workout = Workout(
            name: "Push",
            exercises: [
                WorkoutExercise(
                    exercise: StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)]
                ),
                WorkoutExercise(
                    exercise: StrengthFixtures.pullUp, sets: [StrengthFixtures.set(10, nil)]
                )
            ],
            date: daysAgo(1),
            isCompleted: true
        )

        let summary = StrengthAnalytics.strengthScore(from: [workout], now: now)

        #expect(summary.overallScore > 0)
        #expect(summary.trainedExerciseCount == 2)
        #expect(Set(summary.byRegion.keys) == [.chest, .arms, .back])
        #expect((summary.byRegion[.chest] ?? 0) > 0)
        #expect((summary.byRegion[.arms] ?? 0) > 0)
    }

    @Test func strengthScoreRewardsProgression() {
        let lighter = StrengthAnalytics.strengthScore(
            from: [benchSession(weight: 60, date: daysAgo(2))], now: now
        )
        let heavier = StrengthAnalytics.strengthScore(
            from: [benchSession(weight: 120, date: daysAgo(2))], now: now
        )

        #expect(heavier.overallScore > lighter.overallScore)
        #expect((heavier.byRegion[.chest] ?? 0) > (lighter.byRegion[.chest] ?? 0))

        let both = StrengthAnalytics.strengthScore(
            from: [
                benchSession(weight: 60, date: daysAgo(10)),
                benchSession(weight: 120, date: daysAgo(2))
            ],
            now: now
        )
        #expect(both.weeklyDelta > 0)
        #expect(both.trainedExerciseCount == 1)
    }

    @Test func strengthScoreIgnoresHistoryOutsideTheRecentWindow() {
        let workout = benchSession(weight: 100, date: daysAgo(120))

        #expect(StrengthAnalytics.strengthScore(from: [workout], now: now) == .empty)
    }
}

// MARK: - Tracked Exercises

struct TrackedExerciseTests {

    @Test func trackedExercisesSortByFrequencyThenName() {
        let push = Workout(
            name: "Push",
            exercises: [
                WorkoutExercise(
                    exercise: StrengthFixtures.bench, sets: [StrengthFixtures.set(5, 100)]
                ),
                WorkoutExercise(
                    exercise: StrengthFixtures.squat, sets: [StrengthFixtures.set(5, 140)]
                )
            ],
            date: Date(timeIntervalSince1970: 1_000),
            isCompleted: true
        )
        let pushAgain = StrengthFixtures.session(
            "Push again",
            StrengthFixtures.bench,
            sets: [StrengthFixtures.set(5, 105)],
            date: Date(timeIntervalSince1970: 2_000)
        )
        let unlogged = StrengthFixtures.session(
            "Skipped",
            StrengthFixtures.pullUp,
            sets: [StrengthFixtures.set(10, nil, completed: false)],
            date: Date(timeIntervalSince1970: 3_000)
        )

        let names = StrengthAnalytics.trackedExerciseNames(from: [push, pushAgain, unlogged])

        #expect(names == ["Bench Press", "Back Squat"])
    }
}
