import Foundation

/// A barbell variant available for plate loading calculations.
public enum BarbellType: String, CaseIterable, Codable, Sendable {
    case olympic
    case womens
    case ezCurl
    case trapBar

    /// Bar weight expressed in the requested weight unit.
    public func weight(in unit: WeightUnitSetting) -> Double {
        switch (self, unit) {
        case (.olympic, .lbs): return 45
        case (.olympic, .kg): return 20
        case (.womens, .lbs): return 35
        case (.womens, .kg): return 15
        case (.ezCurl, .lbs): return 25
        case (.ezCurl, .kg): return 10
        case (.trapBar, .lbs): return 55
        case (.trapBar, .kg): return 25
        }
    }

    public var displayName: String {
        switch self {
        case .olympic: return "Olympic"
        case .womens: return "Women's"
        case .ezCurl: return "EZ Curl"
        case .trapBar: return "Trap Bar"
        }
    }
}

/// The number of plates of one weight loaded on each side of the bar.
public struct PlateCount: Equatable, Sendable {
    public var weight: Double
    public var countPerSide: Int

    public init(weight: Double, countPerSide: Int) {
        self.weight = weight
        self.countPerSide = countPerSide
    }
}

/// The result of loading plates to reach a target weight.
public struct PlateBreakdown: Equatable, Sendable {
    public var targetWeight: Double
    public var achievableWeight: Double
    public var barWeight: Double
    public var platesPerSide: [PlateCount]
    public var remainder: Double
    public var unit: WeightUnitSetting

    public init(
        targetWeight: Double,
        achievableWeight: Double,
        barWeight: Double,
        platesPerSide: [PlateCount],
        remainder: Double,
        unit: WeightUnitSetting
    ) {
        self.targetWeight = targetWeight
        self.achievableWeight = achievableWeight
        self.barWeight = barWeight
        self.platesPerSide = platesPerSide
        self.remainder = remainder
        self.unit = unit
    }
}

/// Greedy plate-loading math for common barbells and plate sets.
public enum PlateCalculator {

    // MARK: - Standard Plates

    /// Default plate set for a unit, ordered heaviest to lightest.
    public static func standardPlates(for unit: WeightUnitSetting) -> [Double] {
        switch unit {
        case .lbs: return [45, 35, 25, 10, 5, 2.5]
        case .kg: return [25, 20, 15, 10, 5, 2.5, 1.25]
        }
    }

    // MARK: - Calculation

    /// Calculates the loadable plates per side for `targetWeight`.
    ///
    /// - Parameters:
    ///   - targetWeight: Desired total weight including the bar.
    ///   - unit: Weight unit for the target, bar, and available plates.
    ///   - barType: Barbell used for the lift.
    ///   - availablePlates: Optional custom plate set; defaults to standard plates for `unit`.
    public static func calculate(
        targetWeight: Double,
        unit: WeightUnitSetting,
        barType: BarbellType = .olympic,
        availablePlates: [Double]? = nil
    ) -> PlateBreakdown {
        let barWeight = barType.weight(in: unit)
        let plates = sanitizedPlates(availablePlates ?? standardPlates(for: unit))

        guard targetWeight.isFinite, targetWeight > 0 else {
            return PlateBreakdown(
                targetWeight: 0,
                achievableWeight: barWeight,
                barWeight: barWeight,
                platesPerSide: [],
                remainder: 0,
                unit: unit
            )
        }

        guard targetWeight > barWeight else {
            return PlateBreakdown(
                targetWeight: targetWeight,
                achievableWeight: barWeight,
                barWeight: barWeight,
                platesPerSide: [],
                remainder: 0,
                unit: unit
            )
        }

        let perSideTarget = (targetWeight - barWeight) / 2
        var remainingPerSide = perSideTarget
        var platesPerSide: [PlateCount] = []

        for plate in plates {
            guard remainingPerSide > 0 else { break }
            let rawCount = ((remainingPerSide + 1e-9) / plate).rounded(.down)
            guard rawCount.isFinite, rawCount >= 1 else { continue }
            let count = Int(min(rawCount, 1_000_000_000))
            platesPerSide.append(PlateCount(weight: plate, countPerSide: count))
            remainingPerSide = max(0, remainingPerSide - Double(count) * plate)
        }

        let loadedPerSide = platesPerSide.reduce(0.0) { total, plate in
            total + plate.weight * Double(plate.countPerSide)
        }
        let achievableWeight = barWeight + loadedPerSide * 2
        let rawRemainder = targetWeight - achievableWeight
        let remainder = abs(rawRemainder) < 1e-6 ? 0 : max(0, rawRemainder)

        return PlateBreakdown(
            targetWeight: targetWeight,
            achievableWeight: achievableWeight,
            barWeight: barWeight,
            platesPerSide: platesPerSide,
            remainder: remainder,
            unit: unit
        )
    }

    // MARK: - Helpers

    /// Drops invalid plates, removes duplicates, and orders heaviest first.
    private static func sanitizedPlates(_ plates: [Double]) -> [Double] {
        var seen = Set<Double>()
        let unique = plates.filter { plate in
            plate.isFinite && plate > 0 && seen.insert(plate).inserted
        }
        return unique.sorted(by: >)
    }
}
