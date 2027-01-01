import Foundation

// MARK: - Weekly Targets Summary

/// Weekly target progress and plan-day completion derived strictly from credited workouts.
///
/// Set-based sessions with zero logged sets are excluded from weekly session counts, volume,
/// duration, trailing 4-week averages, and plan-day completion. Non-set modalities (such as
/// duration-only cardio or mobility sessions without sets) remain credited.
public struct WeeklyTargetsSummary: Equatable, Sendable {
    public let weekStart: Date
    public let workoutsDone: Int
    public let workoutsTarget: Int?
    public let weekVolumeKilograms: Double
    public let weekDurationSeconds: TimeInterval
    public let trailingAverageVolumeKilograms: Double?
    public let trailingAverageDurationSeconds: TimeInterval?
    public let hasLoadData: Bool
    public let hasDurationData: Bool
    public let completedDays: Set<Date>

    private let calendar: Calendar

    public init(
        workouts: [Workout],
        plannedWorkoutsThisWeek: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.calendar = calendar
        let startOfWeek = calendar.date(
            from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        ) ?? calendar.startOfDay(for: now)
        self.weekStart = startOfWeek

        let credited = workouts.filter { $0.date <= now && $0.earnsTrainingCredit }
        let weekWorkouts = credited.filter { $0.date >= startOfWeek }

        let trailingStart = calendar.date(byAdding: .day, value: -28, to: startOfWeek)
        let trailingWorkouts: [Workout] = if let trailingStart {
            credited.filter { $0.date >= trailingStart && $0.date < startOfWeek }
        } else {
            []
        }

        self.workoutsDone = weekWorkouts.count
        if plannedWorkoutsThisWeek > 0 {
            self.workoutsTarget = plannedWorkoutsThisWeek
        } else {
            let average = Double(trailingWorkouts.count) / 4.0
            self.workoutsTarget = average.rounded() >= 1 ? Int(average.rounded()) : nil
        }

        self.weekVolumeKilograms = weekWorkouts.totalCompletedVolumeKilograms
        self.weekDurationSeconds = weekWorkouts.totalValidDuration

        let trailingVolume = trailingWorkouts.totalCompletedVolumeKilograms
        self.trailingAverageVolumeKilograms = trailingVolume > 0 ? trailingVolume / 4.0 : nil

        let trailingDuration = trailingWorkouts.totalValidDuration
        self.trailingAverageDurationSeconds = trailingDuration > 0 ? trailingDuration / 4.0 : nil

        self.hasLoadData = credited.contains { $0.completedVolumeKilograms > 0 }
        self.hasDurationData = credited.contains { $0.validDuration > 0 }
        self.completedDays = Set(credited.map { calendar.startOfDay(for: $0.date) })
    }

    /// Whether a calendar day has at least one credited training session.
    public func isDayCompleted(_ date: Date) -> Bool {
        completedDays.contains(calendar.startOfDay(for: date))
    }

    /// Whether a planned day should display as completed.
    ///
    /// Scheduled rest days are never shown as completed even if an unscheduled workout
    /// was logged on that date (the workout still counts toward weekly totals).
    public func isPlanDayCompleted(
        date: Date,
        markedCompleted: Bool,
        isRest: Bool = false
    ) -> Bool {
        guard !isRest else { return false }
        return markedCompleted || isDayCompleted(date)
    }
}
