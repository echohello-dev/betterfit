import Foundation
import Testing

import BetterFit

struct HealthRecordNumericValidationTests {

    // MARK: - Invalid Measurements

    @Test(arguments: ["-1", "NaN", "inf", "-inf", "1e309", "", "invalid"])
    func invalidValuesStayMissingInRecordsAndDailyExports(value: String) throws {
        let export = try parse(value: value)
        #expect(export.records.count == 8)
        for record in export.records {
            #expect(record.value == nil)
            #expect(record.categoryValue == (Double(value) == nil ? value : nil))
            #expect(record.sourceName == "Watch")
            #expect(record.sourceVersion == "1")
            #expect(record.startDate != nil)
            #expect(record.endDate != nil)
            #expect(record.creationDate != nil)
            #expect(record.unit != nil)
        }
        let encoded = try JSONEncoder().encode(export)
        #expect(try JSONDecoder().decode(HealthExport.self, from: encoded) == export)

        let summaries = export.dailySummaries(calendar: utcCalendar)
        #expect(summaries.count == 1)
        let day = try #require(summaries.first)
        #expect(day == DailyHealthSummary(date: day.date))
        #expect(summaries.csvString().split(separator: "\n").last == "2026-04-19T00:00:00Z,,,,,,,,")
        let json = try #require(JSONSerialization.jsonObject(with: summaries.jsonData()) as? [[String: Any]])
        #expect(json.first?.keys.sorted() == ["date"])
    }

    @Test(arguments: ["-1", "NaN", "inf", "-inf", "1e309", "", "invalid"])
    func invalidSamplesDoNotChangeTotalsAveragesOrLatestValidSamples(value: String) throws {
        let valid = try parse(value: "42").records
        let invalid = try parse(value: value, hour: "09").records
        let expected = HealthExport(records: valid).dailySummaries(calendar: utcCalendar)
        for records in [valid + invalid, invalid + valid] {
            let summaries = HealthExport(records: records).dailySummaries(calendar: utcCalendar)
            #expect(summaries == expected)
            #expect(try summaries.jsonData() == expected.jsonData())
        }
    }

    // MARK: - Valid Measurements and Categories

    @Test(arguments: ["0", "12.5"])
    func finiteNonnegativeValuesRemainAvailable(value: String) throws {
        let export = try parse(value: value)
        let expected = try #require(Double(value))
        #expect(export.records.allSatisfy { $0.value == expected && $0.categoryValue == nil })
        let summaries = export.dailySummaries(calendar: utcCalendar)
        let day = try #require(summaries.first)
        #expect(day.stepCount == expected)
        #expect(day.activeEnergyKilocalories == expected)
        #expect(day.basalEnergyKilocalories == expected)
        #expect(day.distanceMetres == expected * 2)
        #expect(day.averageHeartRate == expected)
        #expect(day.restingHeartRate == expected)
        #expect(day.bodyMassKilograms == expected)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode([DailyHealthSummary].self, from: summaries.jsonData()) == summaries)
        if expected == 0 {
            #expect(summaries.csvString().split(separator: "\n").last == "2026-04-19T00:00:00Z,0,0,0,0,0,0,0,")
        }
    }

    @Test(arguments: ["HKCategoryValueSleepAnalysisAsleepCore", "1", "3", "4", "5"])
    func sleepCategoriesStillContributeDuration(value: String) throws {
        let xml = """
        <HealthData>
          <Record type="HKCategoryTypeIdentifierSleepAnalysis" value="\(value)"
            startDate="2026-04-19 08:00:00 +0000" endDate="2026-04-19 09:00:00 +0000"/>
        </HealthData>
        """
        let export = try HealthExportParser.parseExport(xml: xml)
        let record = try #require(export.records.first)
        #expect(record.value == Double(value))
        #expect(record.categoryValue == (Double(value) == nil ? value : nil))
        #expect(export.dailySummaries(calendar: utcCalendar).first?.sleepDuration == 3600)
    }

    // MARK: - Fixtures

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func parse(value: String, hour: String = "08") throws -> HealthExport {
        let types = [
            ("StepCount", "count"), ("HeartRate", "count/min"), ("RestingHeartRate", "count/min"),
            ("ActiveEnergyBurned", "kcal"), ("BasalEnergyBurned", "kcal"),
            ("DistanceWalkingRunning", "m"), ("DistanceCycling", "m"), ("BodyMass", "kg")
        ]
        let records = types.map { type, unit in
            """
            <Record type="HKQuantityTypeIdentifier\(type)" unit="\(unit)" value="\(value)"
              sourceName="Watch" sourceVersion="1" creationDate="2026-04-19 10:00:00 +0000"
              startDate="2026-04-19 \(hour):00:00 +0000" endDate="2026-04-19 \(hour):01:00 +0000"/>
            """
        }.joined(separator: "\n")
        return try HealthExportParser.parseExport(data: Data("<HealthData>\(records)</HealthData>".utf8))
    }
}
