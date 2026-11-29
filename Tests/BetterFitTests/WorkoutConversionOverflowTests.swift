import Foundation
import Testing

import BetterFit

struct WorkoutConversionOverflowTests {

    // MARK: - Duration

    @Test(arguments: ["min", "hr", "h"])
    func overflowingDurationStaysMissingInExports(unit: String) throws {
        let workout = try parse(attributes: "duration=\"1e308\" durationUnit=\"\(unit)\"")
        #expect(workout.duration == nil)
        try expectExport(workout, key: "durationSeconds", column: 4, value: nil)
        let data = try JSONEncoder().encode(workout)
        #expect(try JSONDecoder().decode(ParsedWorkout.self, from: data) == workout)
    }

    @Test(arguments: ["s", "sec", "S", nil] as [String?])
    func largeFiniteDurationInSecondsRemainsAvailable(unit: String?) throws {
        let unitAttribute = unit.map { "durationUnit=\"\($0)\"" } ?? ""
        let workout = try parse(attributes: "duration=\"1e308\" \(unitAttribute)")
        #expect(workout.duration == 1e308)
        try expectExport(workout, key: "durationSeconds", column: 4, value: 1e308)
    }

    // MARK: - Distance

    @Test(arguments: ["km", "mi", "KM", "MI"])
    func overflowingWorkoutDistanceStaysMissingInExports(unit: String) throws {
        let workout = try parse(attributes: "totalDistance=\"1e308\" totalDistanceUnit=\"\(unit)\"")
        #expect(workout.totalDistance == nil)
        #expect(workout.distanceMetres == nil)
        try expectExport(workout, key: "distanceMetres", column: 7, value: nil)
        let summary = try #require(HealthExport(workouts: [workout]).weeklyTrainingSummaries().first)
        #expect(summary.workoutCount == 1)
        #expect(summary.totalDistanceMetres == nil)
    }

    @Test(arguments: ["DistanceWalkingRunning", "DistanceCycling"], ["km", "mi"])
    func overflowingStatisticPreservesRawDataAndFallsBack(type: String, unit: String) throws {
        let statistic = """
        <WorkoutStatistics type="HKQuantityTypeIdentifier\(type)" sum="1e308" unit="\(unit)"/>
        """
        let missing = try parse(statistics: statistic)
        let child = try #require(missing.statistics.first)
        #expect(child.sum == 1e308)
        #expect(child.unit == unit)
        #expect(child.sumMetres == nil)
        #expect(missing.distanceMetres == nil)
        try expectExport(missing, key: "distanceMetres", column: 7, value: nil)
        let data = try JSONEncoder().encode(missing)
        #expect(try JSONDecoder().decode(ParsedWorkout.self, from: data) == missing)

        let fallback = try parse(
            attributes: "totalDistance=\"5\" totalDistanceUnit=\"km\"", statistics: statistic)
        #expect(fallback.distanceMetres == 5000)
        try expectExport(fallback, key: "distanceMetres", column: 7, value: 5000)
    }

    @Test func overflowingWalkingStatisticFallsBackToCycling() throws {
        let workout = try parse(statistics: """
        <WorkoutStatistics type="HKQuantityTypeIdentifierDistanceWalkingRunning" sum="1e308" unit="km"/>
        <WorkoutStatistics type="HKQuantityTypeIdentifierDistanceCycling" sum="2" unit="km"/>
        """)
        #expect(workout.distanceMetres == 2000)
        try expectExport(workout, key: "distanceMetres", column: 7, value: 2000)
    }

    @Test func validChildDistanceSurvivesOverflowingWorkoutTotal() throws {
        let workout = try parse(
            attributes: "totalDistance=\"1e308\" totalDistanceUnit=\"mi\"",
            statistics: """
            <WorkoutStatistics type="HKQuantityTypeIdentifierDistanceWalkingRunning" sum="0" unit="km"/>
            """)
        #expect(workout.totalDistance == nil)
        #expect(workout.distanceMetres == 0)
        try expectExport(workout, key: "distanceMetres", column: 7, value: 0)
    }

    @Test(arguments: ["m", "M", nil] as [String?])
    func largeFiniteDistanceInMetresRemainsAvailable(unit: String?) throws {
        let unitAttribute = unit.map { "totalDistanceUnit=\"\($0)\"" } ?? ""
        let workout = try parse(attributes: "totalDistance=\"1e308\" \(unitAttribute)")
        #expect(workout.distanceMetres == 1e308)
        try expectExport(workout, key: "distanceMetres", column: 7, value: 1e308)
        for type in ["DistanceWalkingRunning", "DistanceCycling"] {
            let child = WorkoutStatistics(type: "HKQuantityTypeIdentifier\(type)", sum: 1e308, unit: unit)
            #expect(child.sumMetres == 1e308)
        }
    }

    // MARK: - Fixtures

    private func parse(attributes: String = "", statistics: String = "") throws -> ParsedWorkout {
        let xml = """
        <HealthData>
          <Workout workoutActivityType="Running" sourceName="Watch"
            startDate="2026-04-19 07:00:00 +0000" \(attributes)>
            \(statistics)
          </Workout>
        </HealthData>
        """
        let workout = try #require(HealthExportParser.parseWorkouts(xml: xml).first)
        #expect(workout.activityType == "Running")
        #expect(workout.sourceName == "Watch")
        #expect(workout.startDate != nil)
        return workout
    }

    private func expectExport(_ workout: ParsedWorkout, key: String, column: Int, value: Double?) throws {
        let objects = try #require(JSONSerialization.jsonObject(with: [workout].jsonData()) as? [[String: Any]])
        #expect(objects.first?[key] as? Double == value)
        let row = try #require([workout].csvString().split(separator: "\n").last)
        let field = row.split(separator: ",", omittingEmptySubsequences: false)[column]
        if let value {
            #expect(Double(field) == value)
        } else {
            #expect(field.isEmpty)
        }
    }
}
