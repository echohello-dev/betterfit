import Foundation

// MARK: - Number formatting

/// Shared numeric display rules for the Ledger UI.
///
/// Values that read as whole numbers drop their decimal; anything else keeps a
/// single significant decimal so a plate change stays legible mid-set.
enum BFFormat {
    /// Whole numbers render as integers, everything else keeps one decimal.
    /// Safely avoids `Double` → `Int` overflow traps for very large or non-finite values.
    static func trimmed(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let maxSafeInt = Double(Int.max / 2)
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            if abs(value) <= maxSafeInt {
                return String(Int(value))
            }
            return String(format: "%.0f", value)
        }
        return String(format: "%.1f", value)
    }

    /// Rounds to the nearest whole number. Used for headline aggregates where a
    /// fractional value would only add noise.
    static func rounded(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let roundedValue = value.rounded()
        let maxSafeInt = Double(Int.max / 2)
        if abs(roundedValue) <= maxSafeInt {
            return String(Int(roundedValue))
        }
        return String(format: "%.0f", roundedValue)
    }
}
