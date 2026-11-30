import Foundation

/// Recorded workout duration compared with a caller-supplied weekly target.
public struct WeeklyTrainingDurationComparison: Equatable, Sendable {
    public let weekStart: Date
    public let recordedSeconds: TimeInterval
    public let targetSeconds: TimeInterval

    public var metTarget: Bool { recordedSeconds >= targetSeconds }
}

public struct WorkoutRecommendation {
    public let workout: Workout
    public let trainingDuration: WeeklyTrainingDurationComparison?
}

extension BetterFit {
    /// Pair an existing catalogue-based recommendation with the recorded
    /// duration for the immediately preceding calendar week.
    ///
    /// Pass summaries from one export snapshot and the calendar used to group
    /// them. A missing duration or invalid target omits the comparison.
    public func getRecommendedWorkout(
        from catalogue: [Exercise],
        weeklySummaries: [WeeklyTrainingSummary],
        weeklyTargetSeconds: TimeInterval,
        calendar: Calendar,
        asOf date: Date,
        avoidingRegionsTrainedSince cutoff: Date? = nil
    ) -> WorkoutRecommendation? {
        let workout: Workout?
        if let cutoff {
            workout = getRecommendedWorkout(from: catalogue, avoidingRegionsTrainedSince: cutoff, asOf: date)
        } else {
            workout = getRecommendedWorkout(from: catalogue)
        }
        guard let workout else { return nil }

        return WorkoutRecommendation(
            workout: workout,
            trainingDuration: previousWeekDuration(
                in: weeklySummaries, targetSeconds: weeklyTargetSeconds, calendar: calendar, asOf: date
            )
        )
    }

    private func previousWeekDuration(
        in summaries: [WeeklyTrainingSummary],
        targetSeconds: TimeInterval,
        calendar: Calendar,
        asOf date: Date
    ) -> WeeklyTrainingDurationComparison? {
        guard targetSeconds.isFinite, targetSeconds > 0,
              date.timeIntervalSinceReferenceDate.isFinite,
              let currentWeek = calendar.dateInterval(of: .weekOfYear, for: date),
              let previousDay = calendar.date(byAdding: .day, value: -1, to: currentWeek.start),
              let previousWeek = calendar.dateInterval(of: .weekOfYear, for: previousDay),
              let duration = summaries.first(where: { $0.weekStart == previousWeek.start })?.totalDuration,
              duration.isFinite, duration >= 0 else { return nil }

        return WeeklyTrainingDurationComparison(
            weekStart: previousWeek.start, recordedSeconds: duration, targetSeconds: targetSeconds)
    }
}
