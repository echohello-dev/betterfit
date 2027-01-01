import Foundation

/// Recent logged workouts, daily counts and the current calendar-day streak.
public struct WorkoutHistorySummary {
    public struct Day: Identifiable {
        public let date: Date
        public let count: Int
        public var id: Date { date }
    }

    public let recent: [Workout]
    public let week: [Day]
    public let streak: Int

    public var weekCount: Int { week.reduce(0) { $0 + $1.count } }

    public init(workouts: [Workout], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let logged = workouts.filter { $0.date <= now }
        // A zero-set set-based session stays in history but is not a training day;
        // non-set modalities remain credited.
        let trained = logged.filter(\.earnsTrainingCredit)
        let counts = trained.reduce(into: [Date: Int]()) { days, workout in
            days[calendar.startOfDay(for: workout.date), default: 0] += 1
        }
        recent = Array(logged.sorted { $0.date > $1.date }.prefix(3))
        week = (-6...0).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map {
                Day(date: $0, count: counts[$0, default: 0])
            }
        }

        var count = 0
        var day = counts[today] != nil ? today : calendar.date(byAdding: .day, value: -1, to: today)
        while let current = day, counts[current] != nil {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: current)
        }
        streak = count
    }
}
