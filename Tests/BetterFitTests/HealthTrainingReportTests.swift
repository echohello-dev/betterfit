import XCTest

@testable import BetterFit

final class HealthTrainingReportTests: XCTestCase {

    // MARK: - Fixtures

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ string: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: string)!
    }

    private func workout(
        _ activityType: String,
        start: String,
        duration: TimeInterval? = nil,
        energy: Double? = nil,
        distanceMetres: Double? = nil,
        averageHeartRate: Double? = nil,
        maximumHeartRate: Double? = nil
    ) -> ParsedWorkout {
        var statistics: [WorkoutStatistics] = []
        if let energy {
            statistics.append(WorkoutStatistics(
                type: "HKQuantityTypeIdentifierActiveEnergyBurned",
                sum: energy,
                unit: "kcal"
            ))
        }
        if let distanceMetres {
            statistics.append(WorkoutStatistics(
                type: "HKQuantityTypeIdentifierDistanceWalkingRunning",
                sum: distanceMetres,
                unit: "m"
            ))
        }
        if averageHeartRate != nil || maximumHeartRate != nil {
            statistics.append(WorkoutStatistics(
                type: "HKQuantityTypeIdentifierHeartRate",
                average: averageHeartRate,
                minimum: nil,
                maximum: maximumHeartRate,
                unit: "count/min"
            ))
        }
        return ParsedWorkout(
            activityType: activityType,
            startDate: date(start),
            duration: duration,
            statistics: statistics
        )
    }

    private func export(_ workouts: [ParsedWorkout]) -> HealthExport {
        HealthExport(workouts: workouts, records: [])
    }

    // MARK: - Report Reading

    private func lines(of report: HealthTrainingReport) -> [String] {
        report.text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    private func headerIndex(in report: HealthTrainingReport) -> Int? {
        lines(of: report).firstIndex { $0.hasPrefix("Week starting") }
    }

    private func weekRows(in report: HealthTrainingReport) -> [[String]] {
        guard let headerIndex = headerIndex(in: report) else { return [] }
        return lines(of: report)
            .dropFirst(headerIndex + 1)
            .prefix { !$0.isEmpty }
            .map { cells(in: $0) }
    }

    /// Cells of one table row. Columns are padded and separated by two spaces,
    /// so the split leaves empty pieces for the padding.
    private func cells(in row: String) -> [String] {
        row.components(separatedBy: "  ")
            .filter { !$0.isEmpty }
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    // MARK: - Weeks

    func testReportListsNewestWeekFirst() {
        let report = export([
            workout("Running", start: "2026-04-13 07:00:00", duration: 1800, energy: 300),
            workout("Cycling", start: "2026-04-20 07:00:00", duration: 3600, energy: 500)
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        let rows = weekRows(in: report)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first?.first, "2026-04-20")
        XCTAssertEqual(rows.last?.first, "2026-04-13")
    }

    func testReportKeepsOnlyTheMostRecentWeeks() {
        let report = export([
            workout("Running", start: "2026-04-06 07:00:00"),
            workout("Running", start: "2026-04-13 07:00:00"),
            workout("Running", start: "2026-04-20 07:00:00")
        ]).trainingReport(weeks: 2, calendar: utcCalendar)

        XCTAssertEqual(report.weeks.count, 2)
        XCTAssertFalse(report.text.contains("2026-04-06"))
        XCTAssertTrue(report.text.contains("2026-04-13"))
        XCTAssertTrue(report.text.contains("2026-04-20"))
    }

    func testReportOfZeroWeeksCoversNothing() {
        let report = export([workout("Running", start: "2026-04-20 07:00:00")])
            .trainingReport(weeks: 0, calendar: utcCalendar)

        XCTAssertTrue(report.weeks.isEmpty)
        XCTAssertTrue(report.text.contains("No workouts found in this export."))
    }

    func testReportCountsTheWholeExport() {
        let report = export([
            workout("Running", start: "2026-04-13 07:00:00"),
            workout("Running", start: "2026-04-20 07:00:00")
        ]).trainingReport(weeks: 1, calendar: utcCalendar)

        XCTAssertTrue(report.text.hasPrefix("Apple Health export: 2 workouts, 0 records, 0 activity summaries"))
    }

    // MARK: - Values

    func testMissingMetricsStayBlank() {
        let report = export([workout("Running", start: "2026-04-20 07:00:00")])
            .trainingReport(weeks: 8, calendar: utcCalendar)

        let row = weekRows(in: report).first
        XCTAssertEqual(row?.count, 8)
        XCTAssertEqual(row?[2], "-")
        XCTAssertEqual(row?[3], "-")
        XCTAssertEqual(row?[4], "-")
        XCTAssertEqual(row?[5], "-")
        XCTAssertEqual(row?[6], "-")
    }

    func testMeasuredZeroIsNotBlank() {
        let report = export([
            workout(
                "Running",
                start: "2026-04-20 07:00:00",
                duration: 0,
                energy: 0,
                distanceMetres: 0,
                averageHeartRate: 0,
                maximumHeartRate: 0
            )
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        let row = weekRows(in: report).first
        XCTAssertEqual(row?[2], "0m")
        XCTAssertEqual(row?[3], "0")
        XCTAssertEqual(row?[4], "0.0")
        XCTAssertEqual(row?[5], "0")
        XCTAssertEqual(row?[6], "0")
    }

    func testTotalsCoverTheReportedWeeks() {
        let report = export([
            workout("Running", start: "2026-04-13 07:00:00", duration: 1800, energy: 300, distanceMetres: 5000),
            workout("Cycling", start: "2026-04-20 07:00:00", duration: 3600, energy: 500, distanceMetres: 10000)
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        XCTAssertTrue(report.text.contains("Total across 2 weeks: 2 workouts, 1h 30m, 800 kcal, 15.0 km"))
    }

    func testDurationIsFormattedInHoursAndMinutes() {
        let report = export([
            workout("Running", start: "2026-04-13 07:00:00", duration: 3661),
            workout("Running", start: "2026-04-20 07:00:00", duration: 2700)
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        let rows = weekRows(in: report)
        XCTAssertEqual(rows.first?[2], "45m")
        XCTAssertEqual(rows.last?[2], "1h 01m")
    }

    func testDurationAboveIntegerRangeUsesMissingMarker() {
        let report = export([
            workout("Running", start: "2026-04-20 07:00:00", duration: Double(Int.max))
        ]).trainingReport(calendar: utcCalendar)

        XCTAssertEqual(weekRows(in: report).first?[2], "-")
        XCTAssertTrue(report.text.contains("Total across 1 week: 1 workout, -"))
    }

    func testDurationTotalCanExceedIntegerRangeAcrossWeeks() {
        let duration = 7_200_000_000_000_000_000.0
        let report = export([
            workout("Running", start: "2026-04-13 07:00:00", duration: duration),
            workout("Running", start: "2026-04-20 07:00:00", duration: duration)
        ]).trainingReport(calendar: utcCalendar)

        XCTAssertEqual(weekRows(in: report).map { $0[2] }, ["2000000000000000h 00m", "2000000000000000h 00m"])
        XCTAssertTrue(report.text.contains("Total across 2 weeks: 2 workouts, -"))
    }

    func testOverflowingWeeklyDurationUsesMissingMarker() {
        let report = export([
            workout("Running", start: "2026-04-20 07:00:00", duration: .greatestFiniteMagnitude),
            workout("Running", start: "2026-04-20 08:00:00", duration: .greatestFiniteMagnitude)
        ]).trainingReport(calendar: utcCalendar)

        XCTAssertEqual(weekRows(in: report).first?[2], "-")
        XCTAssertTrue(report.text.contains("Total across 1 week: 2 workouts, -"))
    }

    func testActivitiesAreListedByName() {
        let report = export([
            workout("Running", start: "2026-04-20 07:00:00"),
            workout("Cycling", start: "2026-04-20 08:00:00"),
            workout("Running", start: "2026-04-20 09:00:00")
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        XCTAssertEqual(weekRows(in: report).first?[7], "Cycling 1, Running 2")
    }

    func testHealthKitActivityIdentifiersAreShortened() {
        let report = export([
            workout("HKWorkoutActivityTypeTraditionalStrengthTraining", start: "2026-04-20 07:00:00")
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        XCTAssertEqual(weekRows(in: report).first?[7], "TraditionalStrengthTraining 1")
    }

    func testHeartRateAndDistanceAreReported() {
        let report = export([
            workout(
                "Running",
                start: "2026-04-20 07:00:00",
                duration: 1800,
                energy: 300,
                distanceMetres: 5000,
                averageHeartRate: 140,
                maximumHeartRate: 160
            )
        ]).trainingReport(weeks: 8, calendar: utcCalendar)

        let row = weekRows(in: report).first
        XCTAssertEqual(row?[3], "300")
        XCTAssertEqual(row?[4], "5.0")
        XCTAssertEqual(row?[5], "140")
        XCTAssertEqual(row?[6], "160")
    }
}
