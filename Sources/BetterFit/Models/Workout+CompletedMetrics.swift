import Foundation

// MARK: - ExerciseSet Completed Metrics

public extension ExerciseSet {
    /// Volume contributed by this set in kilograms (`Double(reps) * weight`),
    /// or `0` when the set was not completed or has non-positive/non-finite values.
    var completedVolumeKilograms: Double {
        guard isCompleted, reps > 0, let weight, weight.isFinite, weight > 0 else {
            return 0
        }
        let volume = Double(reps) * weight
        return volume.isFinite ? volume : 0
    }
}

// MARK: - WorkoutExercise Completed Metrics

public extension WorkoutExercise {
    /// Sets that were actually completed/logged for this exercise, preserving order.
    var completedSets: [ExerciseSet] {
        sets.filter(\.isCompleted)
    }

    /// Number of completed sets for this exercise.
    var completedSetCount: Int {
        completedSets.count
    }

    /// Whether at least one set was completed for this exercise.
    var hasCompletedSets: Bool {
        sets.contains(where: \.isCompleted)
    }

    /// Total volume lifted across completed sets for this exercise, in kilograms.
    var completedVolumeKilograms: Double {
        completedSets.reduce(0.0) { total, set in
            let next = total + set.completedVolumeKilograms
            return next.isFinite ? next : total
        }
    }

    /// Highest-load completed set (tie-broken by highest reps), or `nil` when no
    /// completed set exists.
    var bestCompletedSet: ExerciseSet? {
        completedSets.max { lhs, rhs in
            let lhsWeight = lhs.weight.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
            let rhsWeight = rhs.weight.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
            if lhsWeight != rhsWeight {
                return lhsWeight < rhsWeight
            }
            return lhs.reps < rhs.reps
        }
    }
}

// MARK: - Workout Completed Metrics

public extension Workout {
    /// Exercises that have at least one completed/logged set, preserving order.
    var completedExercises: [WorkoutExercise] {
        exercises.filter(\.hasCompletedSets)
    }

    /// Exercises that were part of the workout plan but had zero completed sets.
    var skippedExercises: [WorkoutExercise] {
        exercises.filter { !$0.hasCompletedSets }
    }

    /// Total number of completed sets across all exercises in this workout.
    var completedSetCount: Int {
        exercises.reduce(0) { $0 + $1.completedSetCount }
    }

    /// Total number of planned sets across all exercises in this workout.
    var plannedSetCount: Int {
        exercises.reduce(0) { $0 + $1.sets.count }
    }

    /// Total volume lifted across completed sets in this workout, in kilograms.
    var completedVolumeKilograms: Double {
        exercises.reduce(0.0) { total, exercise in
            let next = total + exercise.completedVolumeKilograms
            return next.isFinite ? next : total
        }
    }

    /// Valid positive finite duration in seconds, or `0` when absent or invalid.
    var validDuration: TimeInterval {
        guard let duration, duration.isFinite, duration > 0 else {
            return 0
        }
        return duration
    }
}

// MARK: - Sequence Aggregates

public extension Sequence where Element == Workout {
    /// Total completed-set volume across all workouts in this sequence, in kilograms.
    var totalCompletedVolumeKilograms: Double {
        reduce(0.0) { total, workout in
            let next = total + workout.completedVolumeKilograms
            return next.isFinite ? next : total
        }
    }

    /// Total valid training duration across all workouts in this sequence, in seconds.
    var totalValidDuration: TimeInterval {
        reduce(0.0) { total, workout in
            let next = total + workout.validDuration
            return next.isFinite ? next : total
        }
    }
}
