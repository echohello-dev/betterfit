import Foundation

// MARK: - Health Training Report

/// A weekly training report built from a parsed Apple Health export.
///
/// The report holds the weeks it covers, oldest first, and renders a readable
/// table through `text`. A metric that no workout carried stays blank rather
/// than reading as a measured zero.
public struct HealthTrainingReport: Equatable, Sendable {
    /// Weeks covered by the report, oldest first.
    public var weeks: [WeeklyTrainingSummary] {
        didSet { weeksWithOverflow = nil }
    }
    /// Workouts in the whole export, not only the reported weeks.
    public var workoutCount: Int
    /// Records in the whole export.
    public var recordCount: Int
    /// Activity summaries in the whole export.
    public var activitySummaryCount: Int
    /// Calendar the weeks were aggregated in, used to label each week.
    public var calendar: Calendar

    // Keep an overflowed week from appearing as an unmeasured week in the footer.
    fileprivate var weeksWithOverflow: [WeeklyTrainingSummary]?

    public init(
        weeks: [WeeklyTrainingSummary],
        workoutCount: Int = 0,
        recordCount: Int = 0,
        activitySummaryCount: Int = 0,
        calendar: Calendar = .current
    ) {
        self.weeks = weeks
        self.workoutCount = workoutCount
        self.recordCount = recordCount
        self.activitySummaryCount = activitySummaryCount
        self.calendar = calendar
    }

    /// Readable report with one row per week, newest week first.
    public var text: String {
        guard !weeks.isEmpty else {
            return [
                exportLine,
                "",
                "No workouts found in this export."
            ].joined(separator: "\n")
        }

        return [
            exportLine,
            "",
            HealthTrainingReport.table(
                headers: HealthTrainingReport.headers,
                rows: weeks.reversed().map { HealthTrainingReport.row(for: $0, calendar: calendar) }
            ),
            "",
            HealthTrainingReport.totals(for: weeksWithOverflow ?? weeks)
        ].joined(separator: "\n")
    }

    private var exportLine: String {
        let workouts = HealthTrainingReport.count(workoutCount, singular: "workout", plural: "workouts")
        let records = HealthTrainingReport.count(recordCount, singular: "record", plural: "records")
        let summaries = HealthTrainingReport.count(
            activitySummaryCount,
            singular: "activity summary",
            plural: "activity summaries"
        )
        return "Apple Health export: \(workouts), \(records), \(summaries)"
    }
}

// MARK: - Report Building

extension HealthExport {

    /// Build a training report for the most recent weeks of the export.
    ///
    /// Weeks are selected newest last in `weeks`, and `weeks` of zero or less
    /// reports nothing.
    public func trainingReport(weeks: Int = 8, calendar: Calendar = .current) -> HealthTrainingReport {
        let aggregated = weeks > 0
            ? Array(aggregatedTrainingWeeks(calendar: calendar).suffix(weeks))
            : []
        let summaries = aggregated.map(\.omittingOverflowedTotals)
        var report = HealthTrainingReport(
            weeks: summaries,
            workoutCount: workouts.count,
            recordCount: records.count,
            activitySummaryCount: activitySummaries.count,
            calendar: calendar
        )
        if aggregated != summaries { report.weeksWithOverflow = aggregated }
        return report
    }
}

// MARK: - Report Formatting

private extension HealthTrainingReport {

    static var headers: [String] {
        ["Week starting", "Workouts", "Duration", "Energy (kcal)", "Distance (km)", "Avg HR", "Max HR", "Activities"]
    }

    static func row(for summary: WeeklyTrainingSummary, calendar: Calendar) -> [String] {
        [
            date(summary.weekStart, calendar: calendar),
            String(summary.workoutCount),
            duration(summary.totalDuration),
            number(summary.totalActiveEnergyKilocalories, fractionDigits: 0),
            number(summary.totalDistanceMetres.map { $0 / 1000 }, fractionDigits: 1),
            number(summary.averageHeartRate, fractionDigits: 0),
            number(summary.maximumHeartRate, fractionDigits: 0),
            activities(summary.activityCounts)
        ]
    }

    static func table(headers: [String], rows: [[String]]) -> String {
        let widths = headers.indices.map { index in
            max(headers[index].count, rows.map { $0[index].count }.max() ?? 0)
        }
        func render(_ cells: [String]) -> String {
            zip(cells, widths)
                .map { cell, width in cell.padding(toLength: width, withPad: " ", startingAt: 0) }
                .joined(separator: "  ")
                .trimmingTrailingSpaces()
        }
        return ([render(headers)] + rows.map(render)).joined(separator: "\n")
    }

    static func totals(for weeks: [WeeklyTrainingSummary]) -> String {
        let workouts = weeks.reduce(0) { $0 + $1.workoutCount }
        var parts = ["\(workouts) \(workouts == 1 ? "workout" : "workouts")"]
        let durations = weeks.compactMap(\.totalDuration)
        if !durations.isEmpty {
            parts.append(duration(durations.reduce(0, +)))
        }
        let energy = weeks.compactMap(\.totalActiveEnergyKilocalories)
        if !energy.isEmpty {
            let total = energy.reduce(0, +)
            parts.append(total.isFinite ? "\(number(total, fractionDigits: 0)) kcal" : "-")
        }
        let distance = weeks.compactMap(\.totalDistanceMetres)
        if !distance.isEmpty {
            let total = distance.reduce(0, +)
            parts.append(total.isFinite ? "\(number(total / 1000, fractionDigits: 1)) km" : "-")
        }
        let label = weeks.count == 1 ? "week" : "weeks"
        return "Total across \(weeks.count) \(label): " + parts.joined(separator: ", ")
    }

    static func date(_ value: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: value)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    static func number(_ value: Double?, fractionDigits: Int) -> String {
        guard let value else { return "-" }
        return String(format: "%.\(fractionDigits)f", value)
    }

    static func duration(_ seconds: TimeInterval?) -> String {
        guard let seconds, let total = Int(exactly: seconds.rounded()) else { return "-" }
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(String(format: "%02d", minutes))m"
        }
        return "\(minutes)m"
    }

    static func activities(_ counts: [String: Int]) -> String {
        guard !counts.isEmpty else { return "-" }
        return counts.keys.sorted()
            .map { "\(activityName(for: $0)) \(counts[$0] ?? 0)" }
            .joined(separator: ", ")
    }

    static func count(_ value: Int, singular: String, plural: String) -> String {
        "\(value) \(value == 1 ? singular : plural)"
    }

    /// Apple Health writes activity types as `HKWorkoutActivityType` identifiers.
    static func activityName(for activityType: String) -> String {
        let prefix = "HKWorkoutActivityType"
        guard activityType.hasPrefix(prefix) else { return activityType }
        return String(activityType.dropFirst(prefix.count))
    }
}

// MARK: - String Helpers

private extension String {

    func trimmingTrailingSpaces() -> String {
        var result = self
        while result.hasSuffix(" ") {
            result.removeLast()
        }
        return result
    }
}
