import Foundation

// MARK: - WorkoutExercise Training Credit

public extension WorkoutExercise {
    /// Whether this exercise tracks discrete sets.
    var isSetBased: Bool {
        !sets.isEmpty
    }

    /// Whether this exercise counts as performed work for recovery and recommendations.
    ///
    /// Set-based exercises require at least one logged set; non-set exercises (`sets.isEmpty`)
    /// are preserved so non-set modalities keep their recovery signal.
    var hasPerformedWork: Bool {
        isSetBased ? hasCompletedSets : true
    }
}

// MARK: - Workout Training Credit

public extension Workout {
    /// Whether this session uses set-based tracking (explicitly started as a set-tracked
    /// session such as an empty Quick workout, or has at least one planned set).
    var isSetBasedSession: Bool {
        (tracksSets ?? false) || plannedSetCount > 0
    }

    /// Whether this workout earns training credit (recovery, streak, total workouts,
    /// weekly targets, plan-day completion, HealthKit, and plan adaptation).
    ///
    /// - Set-based sessions require at least one completed/logged set.
    /// - Non-set sessions (such as duration-only cardio, mobility without sets, or legacy
    ///   completed records without set entries) remain credited.
    var earnsTrainingCredit: Bool {
        if isSetBasedSession {
            return completedSetCount > 0
        }
        return isCompleted || validDuration > 0 || !exercises.isEmpty
    }

    /// Exercises that count as performed work for recovery and recovery-based recommendations.
    ///
    /// In partial set-based sessions, only exercises with logged sets are returned.
    /// In zero-set set-based sessions, an empty array is returned.
    var creditedExercises: [WorkoutExercise] {
        guard earnsTrainingCredit else { return [] }
        return exercises.filter(\.hasPerformedWork)
    }
}

extension Workout {
    enum CompletionAction {
        case ignoreStale, saveOnly, firstCredit

        var writesHealthKit: Bool { self == .firstCredit }
    }

    func completionAction(in history: [Workout]) -> CompletionAction {
        if history.contains(where: { $0.id == id && $0.earnsTrainingCredit }) {
            return earnsTrainingCredit ? .saveOnly : .ignoreStale
        }
        return earnsTrainingCredit ? .firstCredit : .saveOnly
    }
}
