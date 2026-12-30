import Foundation

// MARK: - Workout Duration Formatting

/// Overflow-safe formatting for saved workout durations.
public enum WorkoutDurationFormatting {
    /// Format a single workout's duration compactly (e.g. `"48 min"`, `"< 1 min"`),
    /// or `nil` when absent, non-positive, non-finite, or outside representable minute bounds.
    public static func sessionDuration(_ seconds: TimeInterval) -> String? {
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
    public static func totalDuration(_ seconds: TimeInterval) -> (value: String, unit: String?) {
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
        let value: String
        if roundedHours.truncatingRemainder(dividingBy: 1) == 0,
           let wholeHours = Int(exactly: roundedHours) {
            value = "\(wholeHours)"
        } else {
            value = String(format: "%.1f", roundedHours)
        }
        return (value, value == "1" ? "hour" : "hours")
    }
}
