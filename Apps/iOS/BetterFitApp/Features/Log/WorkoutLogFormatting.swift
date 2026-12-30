import BetterFit
import Foundation

// MARK: - Workout Log Formatting

/// Unit-aware formatting and grouping helpers for saved workout history.
enum WorkoutLogFormatting {

    struct MonthSection: Identifiable {
        let id: Date
        let title: String
        let workouts: [Workout]

        var sessionCountLabel: String {
            workouts.count == 1 ? "1 session" : "\(workouts.count) sessions"
        }
    }

    // MARK: - Month Grouping

    /// Group workouts by calendar month, sorted newest month and newest session first.
    static func groupByMonth(
        _ workouts: [Workout],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MonthSection] {
        let sorted = workouts.sorted { $0.date > $1.date }
        let currentYear = calendar.component(.year, from: now)

        var buckets: [Date: [Workout]] = [:]
        for workout in sorted {
            let comps = calendar.dateComponents([.year, .month], from: workout.date)
            let monthStart = calendar.date(from: comps) ?? calendar.startOfDay(for: workout.date)
            buckets[monthStart, default: []].append(workout)
        }

        let monthOnlyFormatter = DateFormatter()
        monthOnlyFormatter.calendar = calendar
        monthOnlyFormatter.dateFormat = "MMMM"

        let monthYearFormatter = DateFormatter()
        monthYearFormatter.calendar = calendar
        monthYearFormatter.dateFormat = "MMMM yyyy"

        return buckets.keys.sorted(by: >).map { monthStart in
            let year = calendar.component(.year, from: monthStart)
            let title = year == currentYear
                ? monthOnlyFormatter.string(from: monthStart)
                : monthYearFormatter.string(from: monthStart)
            return MonthSection(
                id: monthStart,
                title: title,
                workouts: buckets[monthStart] ?? []
            )
        }
    }

    // MARK: - Volume & Load

    /// Format a volume stored in kilograms into the user's display unit (compact for headlines/rows).
    static func compactVolume(kilograms: Double, unit: WeightUnitSetting) -> String? {
        guard kilograms.isFinite, kilograms > 0 else { return nil }
        let converted = unit.convert(kilograms, from: .kg)
        guard converted.isFinite, converted > 0 else { return nil }
        if converted >= 1_000_000 {
            return String(format: "%.2fM", converted / 1_000_000)
        }
        if converted >= 1_000 {
            return String(format: "%.1fk", converted / 1_000)
        }
        return BFFormat.rounded(converted)
    }

    /// Format an individual load value (stored in kg) into the user's display unit.
    static func loadValue(kilograms: Double, unit: WeightUnitSetting) -> String {
        let converted = unit.convert(kilograms, from: .kg)
        return BFFormat.trimmed(converted)
    }

    /// Format a single completed set as weight × reps or bodyweight × reps.
    static func setSummary(_ set: ExerciseSet, unit: WeightUnitSetting) -> String {
        let repsLabel = set.reps == 1 ? "1 rep" : "\(set.reps) reps"
        if let weight = set.weight, weight.isFinite, weight > 0 {
            let load = loadValue(kilograms: weight, unit: unit)
            return "\(load) \(unit.rawValue) × \(set.reps)"
        }
        return "Bodyweight × \(repsLabel)"
    }

    /// Format a best completed set label for an exercise subtitle.
    static func bestSetLabel(for exercise: WorkoutExercise, unit: WeightUnitSetting) -> String? {
        guard let best = exercise.bestCompletedSet else { return nil }
        if let weight = best.weight, weight.isFinite, weight > 0 {
            let load = loadValue(kilograms: weight, unit: unit)
            return "Best \(load) \(unit.rawValue) × \(best.reps)"
        }
        let repsLabel = best.reps == 1 ? "1 rep" : "\(best.reps) reps"
        return "Best \(repsLabel)"
    }

    /// Format per-set volume in the user's display unit, or `nil` for bodyweight sets.
    static func setVolume(_ set: ExerciseSet, unit: WeightUnitSetting) -> String? {
        let kilograms = set.completedVolumeKilograms
        guard kilograms > 0 else { return nil }
        let converted = unit.convert(kilograms, from: .kg)
        guard converted.isFinite, converted > 0 else { return nil }
        return "\(BFFormat.rounded(converted)) \(unit.rawValue)"
    }

    // MARK: - Duration

    /// Format a single workout's duration compactly (e.g. `"48 min"`, `"< 1 min"`, or `nil` if absent).
    static func sessionDuration(_ seconds: TimeInterval) -> String? {
        guard seconds.isFinite, seconds > 0,
              let minutes = Int(exactly: (seconds / 60).rounded())
        else {
            return nil
        }
        if minutes < 1 {
            return "< 1 min"
        }
        if minutes >= 60 {
            let hours = minutes / 60
            let rem = minutes % 60
            return rem == 0 ? "\(hours)h" : "\(hours)h \(rem)m"
        }
        return "\(minutes) min"
    }

    /// Format all-time training duration as a value + unit pair so short histories never show `"0 hours"`.
    static func totalDuration(_ seconds: TimeInterval) -> (value: String, unit: String?) {
        guard seconds.isFinite, seconds > 0 else {
            return ("—", nil)
        }
        let totalMinutes = seconds / 60
        guard let roundedMinutes = Int(exactly: totalMinutes.rounded()) else {
            return ("—", nil)
        }
        if totalMinutes < 1 {
            return ("< 1", "min")
        }
        if totalMinutes < 60 {
            return ("\(roundedMinutes)", roundedMinutes == 1 ? "min" : "mins")
        }
        let hours = seconds / 3600
        let roundedHours = (hours * 10).rounded() / 10
        guard roundedHours.isFinite else {
            return ("—", nil)
        }
        let value = BFFormat.trimmed(roundedHours)
        return (value, value == "1" ? "hour" : "hours")
    }

    // MARK: - Row Metadata

    /// Honest metadata line for a saved workout row in `LogView`.
    static func sessionRowMeta(for workout: Workout) -> String {
        var parts: [String] = []
        if let duration = sessionDuration(workout.validDuration) {
            parts.append(duration)
        }
        let completedExercises = workout.completedExercises.count
        let completedSets = workout.completedSetCount
        if completedSets > 0 {
            parts.append(completedExercises == 1 ? "1 exercise" : "\(completedExercises) exercises")
            parts.append(completedSets == 1 ? "1 set" : "\(completedSets) sets")
        } else if !workout.isSetBasedSession, !workout.exercises.isEmpty {
            let count = workout.exercises.count
            parts.append(count == 1 ? "1 exercise" : "\(count) exercises")
        } else if workout.isSetBasedSession || parts.isEmpty {
            parts.append("No sets logged")
        }
        return parts.joined(separator: " · ")
    }
}
