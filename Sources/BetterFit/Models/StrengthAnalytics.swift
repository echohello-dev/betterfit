import Foundation

// MARK: - Personal Records

/// All-time best lifts for a single exercise, derived from completed weighted sets only.
public struct ExercisePR: Identifiable, Equatable, Sendable {
    /// Lowercased exercise name, so the same lift logged with different casing collapses.
    public let id: String
    public let exerciseName: String
    public let heaviestWeightKg: Double
    public let bestEstimated1RMKg: Double
    /// Reps performed on the heaviest completed set.
    public let bestRepsAtHeaviest: Int
    public let bestSingleSetVolumeKg: Double
    /// Date the best estimated 1RM was achieved.
    public let achievedDate: Date

    public init(
        id: String,
        exerciseName: String,
        heaviestWeightKg: Double,
        bestEstimated1RMKg: Double,
        bestRepsAtHeaviest: Int,
        bestSingleSetVolumeKg: Double,
        achievedDate: Date
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.heaviestWeightKg = heaviestWeightKg
        self.bestEstimated1RMKg = bestEstimated1RMKg
        self.bestRepsAtHeaviest = bestRepsAtHeaviest
        self.bestSingleSetVolumeKg = bestSingleSetVolumeKg
        self.achievedDate = achievedDate
    }
}

// MARK: - Detected Workout PRs

/// A record set inside one workout that beats everything in the prior history.
public struct DetectedWorkoutPR: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case estimatedOneRepMax
        case heaviestWeight
        case setVolume
    }

    public let id: UUID
    public let exerciseName: String
    public let kind: Kind
    public let newValueKg: Double
    /// `nil` when the prior history holds no comparable record for this lift.
    public let previousBestKg: Double?

    public init(
        id: UUID = UUID(),
        exerciseName: String,
        kind: Kind,
        newValueKg: Double,
        previousBestKg: Double? = nil
    ) {
        self.id = id
        self.exerciseName = exerciseName
        self.kind = kind
        self.newValueKg = newValueKg
        self.previousBestKg = previousBestKg
    }
}

// MARK: - Strength Score

/// Fitbod-style strength score derived from recent completed sets.
///
/// `@unchecked` because `BodyRegion` is a plain value enum declared outside this file;
/// the region map holds no reference or mutable state.
public struct StrengthScoreSummary: Equatable, @unchecked Sendable {
    /// Mean of the trained region scores. `0` when no completed sets exist in the window.
    public let overallScore: Int
    /// Score of the last 7 days minus the score of the 7 days before that.
    public let weeklyDelta: Int
    public let byRegion: [BodyRegion: Int]
    public let trainedExerciseCount: Int

    public init(
        overallScore: Int,
        weeklyDelta: Int,
        byRegion: [BodyRegion: Int],
        trainedExerciseCount: Int
    ) {
        self.overallScore = overallScore
        self.weeklyDelta = weeklyDelta
        self.byRegion = byRegion
        self.trainedExerciseCount = trainedExerciseCount
    }

    /// Honest zero state used when history holds no usable sets.
    public static let empty = StrengthScoreSummary(
        overallScore: 0, weeklyDelta: 0, byRegion: [:], trainedExerciseCount: 0
    )
}

// MARK: - Progression Points

/// One session's best estimated 1RM for a single exercise.
public struct OneRepMaxPoint: Identifiable, Equatable, Sendable {
    public let id: Date
    public let date: Date
    public let estimated1RMKg: Double
    public let bestWeightKg: Double
    public let reps: Int

    public init(id: Date, date: Date, estimated1RMKg: Double, bestWeightKg: Double, reps: Int) {
        self.id = id
        self.date = date
        self.estimated1RMKg = estimated1RMKg
        self.bestWeightKg = bestWeightKg
        self.reps = reps
    }
}

/// One calendar week of logged training volume.
public struct WeeklyVolumePoint: Identifiable, Equatable, Sendable {
    public let id: Date
    public let weekStart: Date
    public let label: String
    public let volumeKg: Double
    public let sessionCount: Int

    public init(id: Date, weekStart: Date, label: String, volumeKg: Double, sessionCount: Int) {
        self.id = id
        self.weekStart = weekStart
        self.label = label
        self.volumeKg = volumeKg
        self.sessionCount = sessionCount
    }
}

// MARK: - Strength Analytics

/// Pure, deterministic strength analytics over workout history.
///
/// Every function reads completed sets only (`set.isCompleted`), so planned-but-unlogged
/// work never contributes to a record, a chart, or the strength score.
public enum StrengthAnalytics {

    /// Reps beyond this point stop carrying a usable 1RM signal, so estimates are capped.
    public static let maxEstimatedReps = 36

    /// Days of history that feed the overall strength score.
    static let scoreWindowDays = 28

    // MARK: Estimated one rep max

    /// Epley estimate: `weight * (1 + reps / 30)`.
    ///
    /// A single rep is already a one rep max. Non-positive reps, non-finite weights, and
    /// non-positive weights all return `0` rather than a fabricated number.
    public static func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double {
        guard weightKg.isFinite, weightKg > 0, reps > 0 else { return 0 }
        guard reps > 1 else { return weightKg }
        let cappedReps = Double(min(reps, maxEstimatedReps))
        let estimate = weightKg * (1 + cappedReps / 30.0)
        return estimate.isFinite ? estimate : 0
    }

    // MARK: Personal records

    /// Best lifts per exercise across `workouts`, sorted by best estimated 1RM (descending).
    public static func personalRecords(from workouts: [Workout]) -> [ExercisePR] {
        var builders: [String: RecordBuilder] = [:]
        for sample in loggedSetSamples(from: workouts) {
            builders[sample.exerciseKey, default: RecordBuilder()].record(sample)
        }

        return builders
            .map { key, builder in builder.makeRecord(id: key) }
            .sorted { lhs, rhs in
                lhs.bestEstimated1RMKg == rhs.bestEstimated1RMKg
                    ? lhs.id < rhs.id
                    : lhs.bestEstimated1RMKg > rhs.bestEstimated1RMKg
            }
    }

    /// Records set in `workout` that beat everything in `priorHistory` (excluding `workout` itself).
    public static func detectNewPRs(in workout: Workout, against priorHistory: [Workout]) -> [DetectedWorkoutPR] {
        let prior = bests(from: loggedSetSamples(from: priorHistory.filter { $0.id != workout.id }))
        let current = bests(from: loggedSetSamples(from: [workout]))

        return current.keys.sorted().flatMap { key -> [DetectedWorkoutPR] in
            guard let now = current[key] else { return [] }
            let before = prior[key]
            return [
                detection(kind: .estimatedOneRepMax, name: now.exerciseName, new: now.estimated1RMKg,
                          previous: before?.estimated1RMKg),
                detection(kind: .heaviestWeight, name: now.exerciseName, new: now.heaviestWeightKg,
                          previous: before?.heaviestWeightKg),
                detection(kind: .setVolume, name: now.exerciseName, new: now.setVolumeKg,
                          previous: before?.setVolumeKg)
            ].compactMap { $0 }
        }
    }

    // MARK: Progression

    /// Best estimated 1RM per session for `exerciseName`, oldest first.
    ///
    /// Sessions sharing a date collapse to their single best point so chart points stay unique.
    public static func oneRepMaxProgression(for exerciseName: String, in workouts: [Workout]) -> [OneRepMaxPoint] {
        let key = normalizedKey(exerciseName)
        guard !key.isEmpty else { return [] }

        var bestByDate: [Date: LoggedSetSample] = [:]
        for sample in loggedSetSamples(from: workouts) where sample.exerciseKey == key {
            if let existing = bestByDate[sample.date], existing.estimated1RMKg >= sample.estimated1RMKg {
                continue
            }
            bestByDate[sample.date] = sample
        }

        return bestByDate.keys.sorted().compactMap { date in
            guard let sample = bestByDate[date] else { return nil }
            return OneRepMaxPoint(
                id: date,
                date: date,
                estimated1RMKg: sample.estimated1RMKg,
                bestWeightKg: sample.weightKg,
                reps: sample.reps
            )
        }
    }

    /// Logged volume for the last `weeks` calendar weeks, oldest first. Empty weeks are kept.
    public static func weeklyVolumeTrend(
        from workouts: [Workout],
        weeks: Int = 8,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [WeeklyVolumePoint] {
        guard weeks > 0 else { return [] }
        let currentWeekStart = startOfWeek(for: now, calendar: calendar)
        let formatter = weekLabelFormatter(calendar: calendar)

        return (0..<weeks).reversed().compactMap { weeksAgo -> WeeklyVolumePoint? in
            guard let weekStart = calendar.date(byAdding: .day, value: -7 * weeksAgo, to: currentWeekStart),
                  let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart)
            else { return nil }

            let bucket = workouts.filter { $0.date >= weekStart && $0.date < weekEnd && $0.date <= now }
            return WeeklyVolumePoint(
                id: weekStart,
                weekStart: weekStart,
                label: formatter.string(from: weekStart),
                volumeKg: bucket.totalCompletedVolumeKilograms,
                sessionCount: bucket.filter { $0.completedSetCount > 0 }.count
            )
        }
    }

    // MARK: Strength score

    /// Composite strength score from the last `scoreWindowDays` of completed sets.
    ///
    /// Each trained region scores load (best estimated 1RM per exercise), volume, and
    /// consistency. The overall score is the mean of the trained region scores, so a
    /// history without completed sets scores `0` instead of a placeholder.
    public static func strengthScore(from workouts: [Workout], now: Date = Date()) -> StrengthScoreSummary {
        let calendar = Calendar.current
        guard let windowStart = calendar.date(byAdding: .day, value: -scoreWindowDays, to: now),
              let weekStart = calendar.date(byAdding: .day, value: -7, to: now),
              let priorWeekStart = calendar.date(byAdding: .day, value: -14, to: now)
        else { return .empty }

        let recent = regionScores(from: workouts.filter { $0.date >= windowStart && $0.date <= now })
        let thisWeek = overall(from: regionScores(
            from: workouts.filter { $0.date >= weekStart && $0.date <= now }
        ))
        let priorWeek = overall(from: regionScores(
            from: workouts.filter { $0.date >= priorWeekStart && $0.date < weekStart }
        ))

        return StrengthScoreSummary(
            overallScore: overall(from: recent),
            weeklyDelta: thisWeek - priorWeek,
            byRegion: recent,
            trainedExerciseCount: trainedExerciseCount(
                from: workouts.filter { $0.date >= windowStart && $0.date <= now }
            )
        )
    }

    /// Exercises with at least one completed weighted set, most frequently logged first.
    public static func trackedExerciseNames(from workouts: [Workout]) -> [String] {
        var counts: [String: (name: String, sessions: Int)] = [:]
        for workout in workouts {
            var seen: Set<String> = []
            for workoutExercise in workout.exercises {
                let key = normalizedKey(workoutExercise.exercise.name)
                guard !key.isEmpty, !seen.contains(key), hasWeightedCompletedSet(workoutExercise) else {
                    continue
                }
                seen.insert(key)
                var entry = counts[key] ?? (name: workoutExercise.exercise.name, sessions: 0)
                entry.sessions += 1
                counts[key] = entry
            }
        }

        return counts.values
            .sorted { lhs, rhs in
                lhs.sessions == rhs.sessions
                    ? lhs.name.lowercased() < rhs.name.lowercased()
                    : lhs.sessions > rhs.sessions
            }
            .map(\.name)
    }
}

// MARK: - Logged Set Samples

private extension StrengthAnalytics {

    /// A single completed weighted set, flattened for aggregation.
    struct LoggedSetSample {
        let exerciseKey: String
        let exerciseName: String
        let date: Date
        let weightKg: Double
        let reps: Int
        let estimated1RMKg: Double
        let volumeKg: Double
    }

    /// Best values per exercise, used to compare one workout against prior history.
    struct ExerciseBests {
        var exerciseName: String
        var estimated1RMKg = 0.0
        var heaviestWeightKg = 0.0
        var setVolumeKg = 0.0
    }

    /// Accumulates all-time records for one exercise.
    struct RecordBuilder {
        var exerciseName = ""
        var heaviestWeightKg = 0.0
        var bestRepsAtHeaviest = 0
        var bestEstimated1RMKg = 0.0
        var bestSingleSetVolumeKg = 0.0
        var achievedDate: Date?

        mutating func record(_ sample: LoggedSetSample) {
            if sample.weightKg > heaviestWeightKg {
                heaviestWeightKg = sample.weightKg
                bestRepsAtHeaviest = sample.reps
            }
            if sample.estimated1RMKg > bestEstimated1RMKg {
                bestEstimated1RMKg = sample.estimated1RMKg
                achievedDate = sample.date
                exerciseName = sample.exerciseName
            }
            if sample.volumeKg > bestSingleSetVolumeKg {
                bestSingleSetVolumeKg = sample.volumeKg
            }
        }

        func makeRecord(id: String) -> ExercisePR {
            ExercisePR(
                id: id,
                exerciseName: exerciseName,
                heaviestWeightKg: heaviestWeightKg,
                bestEstimated1RMKg: bestEstimated1RMKg,
                bestRepsAtHeaviest: bestRepsAtHeaviest,
                bestSingleSetVolumeKg: bestSingleSetVolumeKg,
                achievedDate: achievedDate ?? .distantPast
            )
        }
    }

    /// Region-level training load accumulated over a window of workouts.
    struct RegionAccumulator {
        var bestOneRepMaxByExercise: [String: Double] = [:]
        var volumeKg = 0.0
        var sessions: Set<UUID> = []
    }

    static func normalizedKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func hasWeightedCompletedSet(_ workoutExercise: WorkoutExercise) -> Bool {
        workoutExercise.sets.contains { set in
            guard set.isCompleted, set.reps > 0, let weight = set.weight else { return false }
            return weight.isFinite && weight > 0
        }
    }

    /// Completed weighted sets in deterministic (date, workout id) order.
    static func loggedSetSamples(from workouts: [Workout]) -> [LoggedSetSample] {
        workouts
            .sorted { lhs, rhs in
                lhs.date == rhs.date ? lhs.id.uuidString < rhs.id.uuidString : lhs.date < rhs.date
            }
            .flatMap { workout in
                workout.exercises.flatMap { workoutExercise -> [LoggedSetSample] in
                    let key = normalizedKey(workoutExercise.exercise.name)
                    guard !key.isEmpty else { return [] }
                    return workoutExercise.sets.compactMap { set in
                        guard set.isCompleted, set.reps > 0, let weight = set.weight,
                              weight.isFinite, weight > 0
                        else { return nil }
                        let oneRepMax = estimatedOneRepMax(weightKg: weight, reps: set.reps)
                        let volume = Double(set.reps) * weight
                        guard oneRepMax > 0, volume.isFinite else { return nil }
                        return LoggedSetSample(
                            exerciseKey: key,
                            exerciseName: workoutExercise.exercise.name,
                            date: set.timestamp ?? workout.date,
                            weightKg: weight,
                            reps: set.reps,
                            estimated1RMKg: oneRepMax,
                            volumeKg: volume
                        )
                    }
                }
            }
    }

    static func bests(from samples: [LoggedSetSample]) -> [String: ExerciseBests] {
        var result: [String: ExerciseBests] = [:]
        for sample in samples {
            var entry = result[sample.exerciseKey]
                ?? ExerciseBests(exerciseName: sample.exerciseName)
            entry.exerciseName = sample.exerciseName
            entry.estimated1RMKg = max(entry.estimated1RMKg, sample.estimated1RMKg)
            entry.heaviestWeightKg = max(entry.heaviestWeightKg, sample.weightKg)
            entry.setVolumeKg = max(entry.setVolumeKg, sample.volumeKg)
            result[sample.exerciseKey] = entry
        }
        return result
    }

    static func detection(
        kind: DetectedWorkoutPR.Kind,
        name: String,
        new: Double,
        previous: Double?
    ) -> DetectedWorkoutPR? {
        guard new > 0, new > (previous ?? 0) else { return nil }
        return DetectedWorkoutPR(
            id: stableUUID(for: "\(kind.rawValue):\(normalizedKey(name))"),
            exerciseName: name,
            kind: kind,
            newValueKg: new,
            previousBestKg: previous
        )
    }

    /// Deterministic identifier so repeated calls return equal records.
    static func stableUUID(for key: String) -> UUID {
        var high: UInt64 = 0xcbf2_9ce4_8422_2325
        var low: UInt64 = 0x9e37_79b9_7f4a_7c15
        for byte in key.utf8 {
            high = (high ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
            low = (low &+ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        var bytes: [UInt8] = []
        for shift in stride(from: 56, through: 0, by: -8) {
            bytes.append(UInt8(truncatingIfNeeded: high >> UInt64(shift)))
            bytes.append(UInt8(truncatingIfNeeded: low >> UInt64(shift)))
        }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    static func startOfWeek(for date: Date, calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date))
            ?? calendar.startOfDay(for: date)
    }

    static func weekLabelFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "d MMM"
        return formatter
    }

    // MARK: Region scoring

    static func regionScores(from workouts: [Workout]) -> [BodyRegion: Int] {
        var accumulators: [BodyRegion: RegionAccumulator] = [:]
        for workout in workouts {
            for workoutExercise in workout.exercises where !workoutExercise.completedSets.isEmpty {
                let regions = Set(workoutExercise.exercise.muscleGroups.map { group in
                    BodyRegion(rawValue: group.bodyMapRegion) ?? .other
                })
                for region in regions {
                    var accumulator = accumulators[region] ?? RegionAccumulator()
                    accumulator.sessions.insert(workout.id)
                    for set in workoutExercise.completedSets {
                        let volume = set.completedVolumeKilograms
                        accumulator.volumeKg += volume
                        guard volume > 0, let weight = set.weight else { continue }
                        let key = normalizedKey(workoutExercise.exercise.name)
                        let oneRepMax = estimatedOneRepMax(weightKg: weight, reps: set.reps)
                        accumulator.bestOneRepMaxByExercise[key] = max(
                            accumulator.bestOneRepMaxByExercise[key] ?? 0, oneRepMax
                        )
                    }
                    accumulators[region] = accumulator
                }
            }
        }
        return accumulators.mapValues(score(for:))
    }

    static func score(for accumulator: RegionAccumulator) -> Int {
        let strengthPoints = accumulator.bestOneRepMaxByExercise.values.reduce(0, +) / 10
        let volumePoints = min(accumulator.volumeKg / 1000, 40)
        let consistencyPoints = Double(min(accumulator.sessions.count, 8)) * 2
        let total = strengthPoints + volumePoints + consistencyPoints
        guard total.isFinite, total > 0 else { return 0 }
        return Int(min(total.rounded(), 1_000_000))
    }

    static func overall(from regionScores: [BodyRegion: Int]) -> Int {
        guard !regionScores.isEmpty else { return 0 }
        let total = regionScores.values.reduce(0, +)
        return Int((Double(total) / Double(regionScores.count)).rounded())
    }

    static func trainedExerciseCount(from workouts: [Workout]) -> Int {
        var keys: Set<String> = []
        for workout in workouts {
            for workoutExercise in workout.exercises where !workoutExercise.completedSets.isEmpty {
                let key = normalizedKey(workoutExercise.exercise.name)
                guard !key.isEmpty else { continue }
                keys.insert(key)
            }
        }
        return keys.count
    }
}
