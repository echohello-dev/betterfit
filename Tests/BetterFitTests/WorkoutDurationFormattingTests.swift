import Foundation
import Testing

@testable import BetterFit

struct WorkoutDurationFormattingTests {
    @Test func roundsSessionDurationConsistentlyAtMinuteAndHourBoundaries() {
        let cases: [(TimeInterval, String)] = [
            (0.1, "< 1 min"), (29.999, "< 1 min"), (30, "1 min"),
            (59.999, "1 min"), (60, "1 min"), (89.999, "1 min"), (90, "2 min"),
            (3599, "1h"), (3600, "1h"), (3630, "1h 1m")
        ]
        for (seconds, expected) in cases {
            #expect(WorkoutDurationFormatting.sessionDuration(seconds) == expected)
        }
    }

    @Test(arguments: [1e22, Double.greatestFiniteMagnitude, .infinity, .nan, 0, -60])
    func outOfRangeAndInvalidDurationsReturnMissingDisplayWithoutTrapping(seconds: TimeInterval) {
        #expect(WorkoutDurationFormatting.sessionDuration(seconds) == nil)
        let total = WorkoutDurationFormatting.totalDuration(seconds)
        #expect(total.value == "—")
        #expect(total.unit == nil)
    }

    @Test func formatsShortMinuteAndHourDurations() {
        #expect(WorkoutDurationFormatting.sessionDuration(20) == "< 1 min")
        #expect(WorkoutDurationFormatting.sessionDuration(60) == "1 min")
        #expect(WorkoutDurationFormatting.sessionDuration(48 * 60) == "48 min")
        #expect(WorkoutDurationFormatting.sessionDuration(3600) == "1h")
        #expect(WorkoutDurationFormatting.sessionDuration(5400) == "1h 30m")

        let subMinute = WorkoutDurationFormatting.totalDuration(20)
        #expect(subMinute.value == "< 1")
        #expect(subMinute.unit == "min")

        let oneMinute = WorkoutDurationFormatting.totalDuration(60)
        #expect(oneMinute.value == "1")
        #expect(oneMinute.unit == "min")

        let minutes = WorkoutDurationFormatting.totalDuration(48 * 60)
        #expect(minutes.value == "48")
        #expect(minutes.unit == "mins")

        let oneHour = WorkoutDurationFormatting.totalDuration(3600)
        #expect(oneHour.value == "1")
        #expect(oneHour.unit == "hour")

        let oneAndHalfHours = WorkoutDurationFormatting.totalDuration(5400)
        #expect(oneAndHalfHours.value == "1.5")
        #expect(oneAndHalfHours.unit == "hours")
    }
}
