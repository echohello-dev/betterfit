import Foundation

// MARK: - Profile Training Summary

/// Honest profile metrics derived strictly from recorded workout history.
public struct ProfileTrainingSummary: Equatable, Sendable {
    public struct Achievement: Identifiable, Equatable, Sendable {
        public let id: String
        public let systemImage: String
        public let title: String
        public let isEarned: Bool

        public init(id: String, systemImage: String, title: String, isEarned: Bool) {
            self.id = id
            self.systemImage = systemImage
            self.title = title
            self.isEarned = isEarned
        }
    }

    public struct Record: Identifiable, Equatable, Sendable {
        public let id: String
        public let exerciseName: String
        public let maxWeightKilograms: Double
        public let date: Date

        public init(exerciseName: String, maxWeightKilograms: Double, date: Date) {
            self.id = "\(exerciseName.lowercased())-\(Int(date.timeIntervalSince1970))"
            self.exerciseName = exerciseName
            self.maxWeightKilograms = maxWeightKilograms
            self.date = date
        }
    }

    public static let heatmapWeekCount = 22
    public static let heatmapDayCount = heatmapWeekCount * 7

    public let totalWorkouts: Int
    public let totalVolumeKilograms: Double
    public let weeklyWorkoutsCount: Int
    public let weeklyVolumeKilograms: Double
    public let weeklyActiveMinutes: Int
    public let heatmapValues: [Int]
    public let achievements: [Achievement]
    public let topPersonalRecords: [Record]

    public var hasHeatmapActivity: Bool {
        heatmapValues.contains { $0 > 0 }
    }

    public var earnedAchievementCount: Int {
        achievements.filter(\.isEarned).count
    }

    public var yearSummaryText: String {
        switch totalWorkouts {
        case 0:
            return "0 workouts logged. Finish a session to start your year."
        case 1:
            return "1 workout logged. Keep the run going."
        default:
            return "\(totalWorkouts) workouts logged. Keep the run going."
        }
    }

    public init(
        workouts: [Workout],
        currentStreak: Int,
        longestStreak: Int,
        personalRecords: [BetterFit.PersonalRecordEntry],
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.totalWorkouts = workouts.count
        self.totalVolumeKilograms = workouts.totalCompletedVolumeKilograms

        let weekStart = calendar.date(
            from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        ) ?? calendar.startOfDay(for: now)
        let weekWorkouts = workouts.filter { $0.date >= weekStart && $0.date <= now }

        self.weeklyWorkoutsCount = weekWorkouts.count
        self.weeklyVolumeKilograms = weekWorkouts.totalCompletedVolumeKilograms
        self.weeklyActiveMinutes = Int((weekWorkouts.totalValidDuration / 60.0).rounded())

        self.heatmapValues = Self.buildHeatmapValues(
            workouts: workouts,
            now: now,
            calendar: calendar
        )
        self.topPersonalRecords = personalRecords.prefix(3).map { entry in
            Record(
                exerciseName: entry.exerciseName,
                maxWeightKilograms: entry.maxWeight,
                date: entry.date
            )
        }
        self.achievements = Self.evaluateAchievements(
            workouts: workouts,
            bestStreak: max(currentStreak, longestStreak),
            personalRecords: personalRecords,
            now: now,
            calendar: calendar
        )
    }

    public func formattedVolume(in unit: WeightUnitSetting) -> String {
        let converted = unit.convert(totalVolumeKilograms, from: .kg)
        guard converted.isFinite, converted > 0 else { return "0" }
        if converted >= 1000 {
            return String(format: "%.0fk", converted / 1000)
        }
        return String(format: "%.0f", converted)
    }

    public func weeklyVolumeK(in unit: WeightUnitSetting) -> Double {
        let converted = unit.convert(weeklyVolumeKilograms, from: .kg)
        guard converted.isFinite, converted > 0 else { return 0 }
        return converted / 1000.0
    }

    private static func buildHeatmapValues(
        workouts: [Workout],
        now: Date,
        calendar: Calendar
    ) -> [Int] {
        var values = Array(repeating: 0, count: heatmapDayCount)
        let today = calendar.startOfDay(for: now)
        for workout in workouts {
            let workoutDay = calendar.startOfDay(for: workout.date)
            let daysAgo = calendar.dateComponents([.day], from: workoutDay, to: today).day ?? -1
            guard daysAgo >= 0, daysAgo < values.count else { continue }
            let index = values.count - 1 - daysAgo
            values[index] = min(4, values[index] + 1)
        }
        return values
    }

    private static func evaluateAchievements(
        workouts: [Workout],
        bestStreak: Int,
        personalRecords: [BetterFit.PersonalRecordEntry],
        now: Date,
        calendar: Calendar
    ) -> [Achievement] {
        let hasBenchMilestone = personalRecords.contains { entry in
            let lift = entry.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return (lift == "bench press" || lift == "barbell bench press") && entry.maxWeight >= 60
        }
        let earlySessionsCount = workouts.filter { workout in
            calendar.component(.hour, from: workout.date) == 6
        }.count
        let monthCutoff = calendar.date(byAdding: .day, value: -30, to: now) ?? now
        let monthlyKilograms = workouts
            .filter { $0.date >= monthCutoff && $0.date <= now }
            .totalCompletedVolumeKilograms
        let monthlyPounds = WeightUnitSetting.lbs.convert(monthlyKilograms, from: .kg)

        return [
            Achievement(
                id: "ten-in-a-row",
                systemImage: "medal.fill",
                title: "Ten in a row",
                isEarned: bestStreak >= 10
            ),
            Achievement(
                id: "bench-press-60kg",
                systemImage: "dumbbell.fill",
                title: "60 kg bench press",
                isEarned: hasBenchMilestone
            ),
            Achievement(
                id: "five-6am-sessions",
                systemImage: "sunrise.fill",
                title: "Five 6am sessions",
                isEarned: earlySessionsCount >= 5
            ),
            Achievement(
                id: "100k-lb-month",
                systemImage: "mountain.2.fill",
                title: "100k lb month",
                isEarned: monthlyPounds >= 100_000
            )
        ]
    }
}

// MARK: - Frequent Workout Entry

/// Aggregates real workout history into ranked, repeatable sessions for Workout Home.
public struct FrequentWorkoutEntry: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let count: Int
    public let lastWorkout: Workout
    public let metaText: String

    public init(
        id: String,
        name: String,
        count: Int,
        lastWorkout: Workout,
        metaText: String
    ) {
        self.id = id
        self.name = name
        self.count = count
        self.lastWorkout = lastWorkout
        self.metaText = metaText
    }

    public static func from(
        workouts: [Workout],
        now: Date = Date(),
        calendar: Calendar = .current,
        limit: Int = 5
    ) -> [FrequentWorkoutEntry] {
        guard limit > 0 else { return [] }

        var grouped: [String: [Workout]] = [:]
        for workout in workouts where !workout.exercises.isEmpty {
            let trimmedName = workout.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else { continue }
            grouped[trimmedName.lowercased(), default: []].append(workout)
        }

        let entries = grouped.compactMap { key, sessions -> FrequentWorkoutEntry? in
            guard let latest = sessions.max(by: { $0.date < $1.date }) else { return nil }
            let displayName = latest.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let count = sessions.count
            let recency = relativeDateLabel(for: latest.date, now: now, calendar: calendar)
            let countLabel = count == 1 ? "Done once" : "Done \(count) times"
            return FrequentWorkoutEntry(
                id: key,
                name: displayName,
                count: count,
                lastWorkout: latest,
                metaText: "\(countLabel) · \(recency)"
            )
        }

        return Array(
            entries
                .sorted { lhs, rhs in
                    if lhs.count != rhs.count { return lhs.count > rhs.count }
                    if lhs.lastWorkout.date != rhs.lastWorkout.date {
                        return lhs.lastWorkout.date > rhs.lastWorkout.date
                    }
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                .prefix(limit)
        )
    }

    public static func relativeDateLabel(
        for date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let startOfDate = calendar.startOfDay(for: date)
        let startOfNow = calendar.startOfDay(for: now)
        let daysAgo = calendar.dateComponents([.day], from: startOfDate, to: startOfNow).day ?? 0

        if daysAgo <= 0 {
            return "today"
        }
        if daysAgo == 1 {
            return "yesterday"
        }
        if daysAgo < 7 {
            let weekday = date.formatted(.dateTime.weekday(.wide))
            return "last \(weekday)"
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}
