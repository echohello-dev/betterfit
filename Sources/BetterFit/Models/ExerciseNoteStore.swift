import Foundation

/// A previous completed performance for an exercise.
public struct PreviousExercisePerformance: Equatable, Sendable {
    public var date: Date
    public var sets: [ExerciseSet]
    public var bestSet: ExerciseSet?

    public init(date: Date, sets: [ExerciseSet], bestSet: ExerciseSet?) {
        self.date = date
        self.sets = sets
        self.bestSet = bestSet
    }

    /// Convenience alias mirroring `ExerciseNoteStore.previousPerformance`.
    public static func previousPerformance(
        for exerciseName: String,
        in history: [Workout],
        excludingWorkoutID: UUID? = nil
    ) -> PreviousExercisePerformance? {
        ExerciseNoteStore.previousPerformance(
            for: exerciseName,
            in: history,
            excludingWorkoutID: excludingWorkoutID
        )
    }
}

/// UserDefaults-backed per-exercise notes keyed by normalized exercise name.
public final class ExerciseNoteStore {

    // MARK: - Storage

    /// Prefix for stored keys; `UserDefaults` keys are namespaced to avoid collisions.
    public static let keyPrefix = "betterfit.exerciseNote."

    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    // MARK: - Notes

    /// Returns the stored note for `exerciseName`, or an empty string when none exists.
    public func note(for exerciseName: String) -> String {
        let key = storageKey(for: exerciseName)
        guard !key.isEmpty else { return "" }
        return userDefaults.string(forKey: key) ?? ""
    }

    /// Stores a trimmed note for `exerciseName`. Blank notes remove the stored value.
    public func setNote(_ note: String, for exerciseName: String) {
        let key = storageKey(for: exerciseName)
        guard !key.isEmpty else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            userDefaults.removeObject(forKey: key)
        } else {
            userDefaults.set(trimmed, forKey: key)
        }
    }

    // MARK: - Previous Performance

    /// Returns the most recent completed workout with at least one completed set for
    /// `exerciseName` (case-insensitive), optionally skipping one workout.
    public static func previousPerformance(
        for exerciseName: String,
        in history: [Workout],
        excludingWorkoutID: UUID? = nil
    ) -> PreviousExercisePerformance? {
        let target = normalizedName(exerciseName)
        guard !target.isEmpty else { return nil }

        var best: (workoutDate: Date, sets: [ExerciseSet])?

        for workout in history {
            guard workout.isCompleted else { continue }
            if let excludingWorkoutID, workout.id == excludingWorkoutID { continue }

            let completedSets = workout.exercises
                .filter { normalizedName($0.exercise.name) == target }
                .flatMap(\.sets)
                .filter(\.isCompleted)
            guard !completedSets.isEmpty else { continue }

            if let current = best {
                if workout.date > current.workoutDate {
                    best = (workout.date, completedSets)
                }
            } else {
                best = (workout.date, completedSets)
            }
        }

        guard let best else { return nil }
        let bestSet = best.sets.max { lhs, rhs in
            let lhsWeight = lhs.weight.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
            let rhsWeight = rhs.weight.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
            if lhsWeight != rhsWeight {
                return lhsWeight < rhsWeight
            }
            return lhs.reps < rhs.reps
        }
        return PreviousExercisePerformance(date: best.workoutDate, sets: best.sets, bestSet: bestSet)
    }

    // MARK: - Keys

    private func storageKey(for exerciseName: String) -> String {
        let normalized = Self.normalizedName(exerciseName)
        guard !normalized.isEmpty else { return "" }
        return Self.keyPrefix + normalized
    }

    private static func normalizedName(_ exerciseName: String) -> String {
        exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
