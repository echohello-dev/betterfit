import XCTest
@testable import BetterFit

final class PlateCalculatorTests: XCTestCase {

    // MARK: - Barbell Types

    func testBarbellTypeWeightsInPounds() {
        XCTAssertEqual(BarbellType.olympic.weight(in: .lbs), 45, accuracy: 0.0001)
        XCTAssertEqual(BarbellType.womens.weight(in: .lbs), 35, accuracy: 0.0001)
        XCTAssertEqual(BarbellType.ezCurl.weight(in: .lbs), 25, accuracy: 0.0001)
        XCTAssertEqual(BarbellType.trapBar.weight(in: .lbs), 55, accuracy: 0.0001)
    }

    func testBarbellTypeWeightsInKilograms() {
        XCTAssertEqual(BarbellType.olympic.weight(in: .kg), 20, accuracy: 0.0001)
        XCTAssertEqual(BarbellType.womens.weight(in: .kg), 15, accuracy: 0.0001)
        XCTAssertEqual(BarbellType.ezCurl.weight(in: .kg), 10, accuracy: 0.0001)
        XCTAssertEqual(BarbellType.trapBar.weight(in: .kg), 25, accuracy: 0.0001)
    }

    func testBarbellTypeDisplayNamesAndCases() {
        XCTAssertEqual(BarbellType.allCases.count, 4)
        XCTAssertEqual(BarbellType.olympic.displayName, "Olympic")
        XCTAssertEqual(BarbellType.womens.displayName, "Women's")
        XCTAssertEqual(BarbellType.ezCurl.displayName, "EZ Curl")
        XCTAssertEqual(BarbellType.trapBar.displayName, "Trap Bar")
    }

    // MARK: - Pounds

    func testOlympicBarSinglePlatePair() {
        let result = PlateCalculator.calculate(targetWeight: 135, unit: .lbs)

        XCTAssertEqual(result.targetWeight, 135, accuracy: 0.0001)
        XCTAssertEqual(result.barWeight, 45, accuracy: 0.0001)
        XCTAssertEqual(result.achievableWeight, 135, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(result.unit, .lbs)
        XCTAssertEqual(result.platesPerSide, [PlateCount(weight: 45, countPerSide: 1)])
    }

    func testOlympicBarMultiplePlatesPerSide() {
        let result = PlateCalculator.calculate(targetWeight: 225, unit: .lbs)

        XCTAssertEqual(result.achievableWeight, 225, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(result.platesPerSide, [PlateCount(weight: 45, countPerSide: 2)])
    }

    func testMixedPlatesUseGreedyDescendingOrder() {
        // (185 - 45) / 2 = 70 per side -> 45 + 25
        let result = PlateCalculator.calculate(targetWeight: 185, unit: .lbs)

        XCTAssertEqual(result.achievableWeight, 185, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(
            result.platesPerSide,
            [
                PlateCount(weight: 45, countPerSide: 1),
                PlateCount(weight: 25, countPerSide: 1)
            ]
        )
    }

    func testFractionalPlatesProduceExactAchievableWeight() {
        // (155 - 45) / 2 = 55 per side -> 45 + 10
        let result = PlateCalculator.calculate(targetWeight: 155, unit: .lbs)

        XCTAssertEqual(result.achievableWeight, 155, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(
            result.platesPerSide,
            [
                PlateCount(weight: 45, countPerSide: 1),
                PlateCount(weight: 10, countPerSide: 1)
            ]
        )
    }

    func testNonLoadedWeightReportsRemainder() {
        // 137.5 -> 46.25 per side -> only a 45 fits; achievable 135, remainder 2.5.
        let result = PlateCalculator.calculate(targetWeight: 137.5, unit: .lbs)

        XCTAssertEqual(result.targetWeight, 137.5, accuracy: 0.0001)
        XCTAssertEqual(result.achievableWeight, 135, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 2.5, accuracy: 0.0001)
        XCTAssertEqual(result.platesPerSide, [PlateCount(weight: 45, countPerSide: 1)])
    }

    func testOddPoundTargetRemainderIsExact() {
        // 138 -> 46.5 per side -> 45 fits; achievable 135, remainder 3.
        let result = PlateCalculator.calculate(targetWeight: 138, unit: .lbs)

        XCTAssertEqual(result.achievableWeight, 135, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 3, accuracy: 0.0001)
    }

    // MARK: - Kilograms

    func testKilogramPlates() {
        // (100 - 20) / 2 = 40 kg per side -> 25 + 15
        let result = PlateCalculator.calculate(targetWeight: 100, unit: .kg)

        XCTAssertEqual(result.barWeight, 20, accuracy: 0.0001)
        XCTAssertEqual(result.achievableWeight, 100, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(result.unit, .kg)
        XCTAssertEqual(
            result.platesPerSide,
            [
                PlateCount(weight: 25, countPerSide: 1),
                PlateCount(weight: 15, countPerSide: 1)
            ]
        )
    }

    func testKilogramFractionalPlates() {
        // (62.5 - 20) / 2 = 21.25 per side -> 20 + 1.25
        let result = PlateCalculator.calculate(targetWeight: 62.5, unit: .kg)

        XCTAssertEqual(result.achievableWeight, 62.5, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(
            result.platesPerSide,
            [
                PlateCount(weight: 20, countPerSide: 1),
                PlateCount(weight: 1.25, countPerSide: 1)
            ]
        )
    }

    func testKilogramRemainder() {
        // 101 kg -> 40.5 per side -> 25 + 15 = 40; achievable 100, remainder 1.
        let result = PlateCalculator.calculate(targetWeight: 101, unit: .kg)

        XCTAssertEqual(result.achievableWeight, 100, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 1, accuracy: 0.0001)
    }

    // MARK: - Other Bars

    func testWomenBarAndEzCurlAndTrapBar() {
        let womens = PlateCalculator.calculate(targetWeight: 95, unit: .lbs, barType: .womens)
        XCTAssertEqual(womens.barWeight, 35, accuracy: 0.0001)
        XCTAssertEqual(womens.achievableWeight, 95, accuracy: 0.0001)
        XCTAssertEqual(
            womens.platesPerSide,
            [
                PlateCount(weight: 25, countPerSide: 1),
                PlateCount(weight: 5, countPerSide: 1)
            ]
        )

        let ezCurl = PlateCalculator.calculate(targetWeight: 65, unit: .lbs, barType: .ezCurl)
        XCTAssertEqual(ezCurl.barWeight, 25, accuracy: 0.0001)
        XCTAssertEqual(ezCurl.achievableWeight, 65, accuracy: 0.0001)
        XCTAssertEqual(
            ezCurl.platesPerSide,
            [PlateCount(weight: 10, countPerSide: 2)]
        )

        let trapBar = PlateCalculator.calculate(targetWeight: 225, unit: .lbs, barType: .trapBar)
        XCTAssertEqual(trapBar.barWeight, 55, accuracy: 0.0001)
        XCTAssertEqual(trapBar.achievableWeight, 225, accuracy: 0.0001)
        XCTAssertEqual(
            trapBar.platesPerSide,
            [
                PlateCount(weight: 45, countPerSide: 1),
                PlateCount(weight: 35, countPerSide: 1),
                PlateCount(weight: 5, countPerSide: 1)
            ]
        )
    }

    // MARK: - Edge Cases

    func testTargetAtOrBelowBarWeightReturnsBarOnly() {
        let atBar = PlateCalculator.calculate(targetWeight: 45, unit: .lbs)
        XCTAssertEqual(atBar.achievableWeight, 45, accuracy: 0.0001)
        XCTAssertEqual(atBar.platesPerSide, [])
        XCTAssertEqual(atBar.remainder, 0, accuracy: 0.0001)

        let belowBar = PlateCalculator.calculate(targetWeight: 30, unit: .lbs)
        XCTAssertEqual(belowBar.achievableWeight, 45, accuracy: 0.0001)
        XCTAssertEqual(belowBar.platesPerSide, [])
        XCTAssertEqual(belowBar.remainder, 0, accuracy: 0.0001)
    }

    func testNegativeAndZeroTargetsReturnBarOnly() {
        for target in [-100.0, -0.0, 0.0] {
            let result = PlateCalculator.calculate(targetWeight: target, unit: .kg)
            XCTAssertEqual(result.achievableWeight, 20, accuracy: 0.0001)
            XCTAssertEqual(result.barWeight, 20, accuracy: 0.0001)
            XCTAssertEqual(result.platesPerSide, [])
            XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        }
    }

    func testNonFiniteTargetsReturnBarOnly() {
        for target in [Double.nan, Double.infinity, -Double.infinity] {
            let result = PlateCalculator.calculate(targetWeight: target, unit: .lbs)
            XCTAssertEqual(result.achievableWeight, 45, accuracy: 0.0001)
            XCTAssertEqual(result.barWeight, 45, accuracy: 0.0001)
            XCTAssertEqual(result.platesPerSide, [])
            XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
            XCTAssertEqual(result.targetWeight, 0, accuracy: 0.0001)
        }
    }

    func testHugeFiniteTargetDoesNotTrap() {
        let result = PlateCalculator.calculate(targetWeight: Double.greatestFiniteMagnitude, unit: .lbs)

        XCTAssertEqual(result.barWeight, 45, accuracy: 0.0001)
        XCTAssertTrue(result.achievableWeight.isFinite)
        XCTAssertTrue(result.remainder.isFinite)
        XCTAssertFalse(result.platesPerSide.isEmpty)
    }

    func testCustomAvailablePlatesAreSortedAndFiltered() {
        let result = PlateCalculator.calculate(
            targetWeight: 185,
            unit: .lbs,
            availablePlates: [5, 45, 25, -10, .nan, 0]
        )

        XCTAssertEqual(result.achievableWeight, 185, accuracy: 0.0001)
        XCTAssertEqual(result.remainder, 0, accuracy: 0.0001)
        XCTAssertEqual(
            result.platesPerSide,
            [
                PlateCount(weight: 45, countPerSide: 1),
                PlateCount(weight: 25, countPerSide: 1)
            ]
        )
    }

    func testEmptyAvailablePlatesReturnsBarWithRemainder() {
        let result = PlateCalculator.calculate(
            targetWeight: 135,
            unit: .lbs,
            availablePlates: []
        )

        XCTAssertEqual(result.barWeight, 45, accuracy: 0.0001)
        XCTAssertEqual(result.achievableWeight, 45, accuracy: 0.0001)
        XCTAssertEqual(result.platesPerSide, [])
        XCTAssertEqual(result.remainder, 90, accuracy: 0.0001)
    }

    func testStandardPlateSets() {
        XCTAssertEqual(
            PlateCalculator.standardPlates(for: .lbs),
            [45, 35, 25, 10, 5, 2.5]
        )
        XCTAssertEqual(
            PlateCalculator.standardPlates(for: .kg),
            [25, 20, 15, 10, 5, 2.5, 1.25]
        )
    }
}
