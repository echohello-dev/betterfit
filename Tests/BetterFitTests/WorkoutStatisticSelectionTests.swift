import Foundation
import Testing

import BetterFit

struct WorkoutStatisticSelectionTests {

    // MARK: - Unusable Entries

    @Test(arguments: ["unknown", ""])
    func unsupportedEntriesDoNotHideLaterUsableValues(unit: String) throws {
        let unsupported = [
            "ActiveEnergyBurned", "BasalEnergyBurned", "DistanceWalkingRunning", "DistanceCycling",
            "HeartRate", "StepCount"
        ].map { type in
            statistic(type, "unit=\"\(unit)\" sum=\"999\" average=\"999\" minimum=\"999\" maximum=\"999\"")
        }.joined()
        let workout = try parse(unsupported + validStatistics)

        expectValidSummaries(workout)
        #expect(workout.statistics.count == 12)
        #expect(workout.statistic(for: .activeEnergy)?.sum == 999)
        #expect(workout.statistic(for: .heartRate)?.unit == unit)
        let data = try JSONEncoder().encode(workout)
        #expect(try JSONDecoder().decode(ParsedWorkout.self, from: data) == workout)
    }

    @Test(arguments: ["", "-1", "NaN", "inf"])
    func missingOrRejectedNumbersDoNotHideLaterUsableValues(value: String) throws {
        let missing = [
            "ActiveEnergyBurned", "BasalEnergyBurned", "DistanceWalkingRunning", "DistanceCycling",
            "HeartRate", "StepCount"
        ].map { type in
            statistic(type, "sum=\"\(value)\" average=\"\(value)\" minimum=\"\(value)\" maximum=\"\(value)\"")
        }.joined()
        let workout = try parse(missing + validStatistics)

        expectValidSummaries(workout)
        #expect(workout.statistic(for: .heartRate)?.average == nil)
        #expect(workout.statistics.count == 12)
    }

    @Test func heartRateFieldsSelectTheirFirstUsableValueIndependently() throws {
        let workout = try parse(
            statistic("HeartRate", "average=\"130\" unit=\"count/min\"")
                + statistic("HeartRate", "average=\"150\" minimum=\"100\" unit=\"COUNT/MIN\"")
                + statistic("HeartRate", "minimum=\"90\" maximum=\"180\"")
                + statistic("HeartRate", "maximum=\"190\" unit=\"count/min\"")
        )

        #expect(workout.averageHeartRate == 130)
        #expect(workout.minimumHeartRate == 100)
        #expect(workout.maximumHeartRate == 180)
    }

    // MARK: - Precedence

    @Test func distanceSkipsOverflowBeforeApplyingKindAndTotalPrecedence() throws {
        let unusable = statistic("DistanceWalkingRunning", "sum=\"1e308\" unit=\"km\"")
        let cycling = statistic("DistanceCycling", "sum=\"3\" unit=\"km\"")
        let running = statistic("DistanceWalkingRunning", "sum=\"2\" unit=\"km\"")

        for statistics in [unusable + cycling + running, unusable + running + cycling] {
            let workout = try parse(statistics)
            #expect(workout.distanceMetres == 2000)
            #expect(workout.statistic(for: .distanceWalkingRunning)?.sum == 1e308)
        }
        #expect(try parse(unusable + cycling).distanceMetres == 3000)
        #expect(try parse(unusable).distanceMetres == 8000)
    }

    @Test func firstUsableValueIncludingZeroWinsOverLaterEntriesAndTotals() throws {
        let zeros = [
            "ActiveEnergyBurned", "BasalEnergyBurned", "DistanceWalkingRunning", "DistanceCycling",
            "HeartRate", "StepCount"
        ].map { statistic($0, "sum=\"0\" average=\"0\" minimum=\"0\" maximum=\"0\"") }.joined()
        let workout = try parse(zeros + validStatistics)

        #expect(workout.activeEnergyKilocalories == 0)
        #expect(workout.basalEnergyKilocalories == 0)
        #expect(workout.distanceMetres == 0)
        #expect(workout.averageHeartRate == 0)
        #expect(workout.minimumHeartRate == 0)
        #expect(workout.maximumHeartRate == 0)
        #expect(workout.stepCount == 0)
    }

    // MARK: - Analytics and Exports

    @Test func laterUsableValuesReachWeeklySummariesAndExports() throws {
        let unusable = [
            "ActiveEnergyBurned", "BasalEnergyBurned", "DistanceWalkingRunning", "DistanceCycling",
            "HeartRate", "StepCount"
        ].map { statistic($0, "unit=\"unknown\" sum=\"999\" average=\"999\" maximum=\"999\"") }.joined()
        let workout = try parse(unusable + validStatistics)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let week = try #require(HealthExport(workouts: [workout]).weeklyTrainingSummaries(calendar: calendar).first)

        #expect(week.workoutCount == 1)
        #expect(week.totalActiveEnergyKilocalories == 100)
        #expect(week.totalDistanceMetres == 2000)
        #expect(week.averageHeartRate == 140)
        #expect(week.maximumHeartRate == 180)
        let row = try #require([workout].csvString().split(separator: "\n").last)
        #expect(row == "Running,,2026-04-19T07:00:00Z,,,100,20,2000,140,100,180,500")
        let json = try #require(JSONSerialization.jsonObject(with: [workout].jsonData()) as? [[String: Any]])
        let exported = try #require(json.first)
        #expect(exported["activeEnergyKilocalories"] as? Double == 100)
        #expect(exported["basalEnergyKilocalories"] as? Double == 20)
        #expect(exported["distanceMetres"] as? Double == 2000)
        #expect(exported["averageHeartRateBPM"] as? Double == 140)
        #expect(exported["minimumHeartRateBPM"] as? Double == 100)
        #expect(exported["maximumHeartRateBPM"] as? Double == 180)
        #expect(exported["stepCount"] as? Double == 500)
    }

    // MARK: - Fixtures

    private var validStatistics: String {
        statistic("ActiveEnergyBurned", "sum=\"100\" unit=\"KCAL\"")
            + statistic("BasalEnergyBurned", "sum=\"20\" unit=\"kcal\"")
            + statistic("DistanceWalkingRunning", "sum=\"2\" unit=\"KM\"")
            + statistic("DistanceCycling", "sum=\"3\" unit=\"km\"")
            + statistic("HeartRate", "average=\"140\" minimum=\"100\" maximum=\"180\" unit=\"count/min\"")
            + statistic("StepCount", "sum=\"500\" unit=\"COUNT\"")
    }

    private func expectValidSummaries(_ workout: ParsedWorkout) {
        #expect(workout.activeEnergyKilocalories == 100)
        #expect(workout.basalEnergyKilocalories == 20)
        #expect(workout.distanceMetres == 2000)
        #expect(workout.averageHeartRate == 140)
        #expect(workout.minimumHeartRate == 100)
        #expect(workout.maximumHeartRate == 180)
        #expect(workout.stepCount == 500)
    }

    private func statistic(_ type: String, _ attributes: String) -> String {
        "<WorkoutStatistics type=\"HKQuantityTypeIdentifier\(type)\" \(attributes)/>"
    }

    private func parse(_ statistics: String) throws -> ParsedWorkout {
        try #require(HealthExportParser.parseWorkouts(xml: """
            <HealthData>
              <Workout workoutActivityType="Running" startDate="2026-04-19 07:00:00 +0000"
                totalEnergyBurned="900" totalEnergyBurnedUnit="kcal"
                totalDistance="8" totalDistanceUnit="km">
                \(statistics)
              </Workout>
            </HealthData>
            """).first)
    }
}
