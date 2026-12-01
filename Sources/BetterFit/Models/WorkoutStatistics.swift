import Foundation

// MARK: - WorkoutStatistics

/// A single child `WorkoutStatistics` element nested under a `Workout`
/// in an Apple Health export.
///
/// HealthKit writes one of these per quantity type for the workout window,
/// for example active energy, distance, or heart rate. Fields that a given
/// type does not carry stay nil. A heart-rate statistic uses average,
/// minimum, and maximum. A distance or energy statistic uses sum.
public struct WorkoutStatistics: Codable, Equatable, Sendable {
    public var type: String
    public var startDate: Date?
    public var endDate: Date?
    public var sum: Double?
    public var average: Double?
    public var minimum: Double?
    public var maximum: Double?
    public var unit: String?

    public init(
        type: String,
        startDate: Date? = nil,
        endDate: Date? = nil,
        sum: Double? = nil,
        average: Double? = nil,
        minimum: Double? = nil,
        maximum: Double? = nil,
        unit: String? = nil
    ) {
        self.type = type
        self.startDate = startDate
        self.endDate = endDate
        self.sum = sum
        self.average = average
        self.minimum = minimum
        self.maximum = maximum
        self.unit = unit
    }

    // MARK: - Kind

    /// Coarse classification of the statistic type.
    public enum Kind: Equatable, Sendable {
        case activeEnergy
        case basalEnergy
        case distanceWalkingRunning
        case distanceCycling
        case heartRate
        case stepCount
        case other(String)
    }

    public var kind: Kind {
        switch type {
        case "HKQuantityTypeIdentifierActiveEnergyBurned":
            return .activeEnergy
        case "HKQuantityTypeIdentifierBasalEnergyBurned":
            return .basalEnergy
        case "HKQuantityTypeIdentifierDistanceWalkingRunning":
            return .distanceWalkingRunning
        case "HKQuantityTypeIdentifierDistanceCycling":
            return .distanceCycling
        case "HKQuantityTypeIdentifierHeartRate":
            return .heartRate
        case "HKQuantityTypeIdentifierStepCount":
            return .stepCount
        default:
            return .other(type)
        }
    }

    // MARK: - Normalised Values

    /// A finite, non-negative energy sum in kilocalories, or nil when the
    /// measurement or unit cannot be used.
    public var sumKilocalories: Double? {
        guard kind == .activeEnergy || kind == .basalEnergy, let sum, sum.isFinite, sum >= 0 else {
            return nil
        }
        switch unit?.lowercased() {
        case "kcal", "cal", nil:
            // Health export writes energy in kcal by default. Small "cal"
            // values in the wild are also kilocalories in this context.
            return sum
        case "kj":
            return sum / 4.184
        case "j":
            return sum / 4184
        default:
            return nil
        }
    }

    /// Sum expressed in metres, or nil when this is not a distance statistic
    /// or the unit cannot be normalised to a finite value.
    public var sumMetres: Double? {
        guard kind == .distanceWalkingRunning || kind == .distanceCycling, let sum else {
            return nil
        }
        let metres: Double
        switch unit?.lowercased() {
        case "km":
            metres = sum * 1000
        case "mi":
            metres = sum * 1609.344
        case "m", nil:
            metres = sum
        default:
            return nil
        }
        return metres.isFinite ? metres : nil
    }
}

// MARK: - ParsedWorkout

/// A workout parsed from an Apple Health export, with its child statistics.
public struct ParsedWorkout: Codable, Equatable, Sendable {
    public var activityType: String
    public var sourceName: String?
    public var sourceVersion: String?
    public var creationDate: Date?
    public var startDate: Date?
    public var endDate: Date?
    /// Duration in seconds, normalised from the export duration and unit.
    /// Nil when the export has an explicitly unsupported duration unit or
    /// conversion to seconds overflows.
    public var duration: TimeInterval?
    /// Total energy burned in kilocalories as written on the workout element.
    public var totalEnergyBurned: Double?
    /// Total distance in metres as written on the workout element.
    public var totalDistance: Double?
    public var statistics: [WorkoutStatistics]

    public init(
        activityType: String,
        sourceName: String? = nil,
        sourceVersion: String? = nil,
        creationDate: Date? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        duration: TimeInterval? = nil,
        totalEnergyBurned: Double? = nil,
        totalDistance: Double? = nil,
        statistics: [WorkoutStatistics] = []
    ) {
        self.activityType = activityType
        self.sourceName = sourceName
        self.sourceVersion = sourceVersion
        self.creationDate = creationDate
        self.startDate = startDate
        self.endDate = endDate
        self.duration = duration
        self.totalEnergyBurned = totalEnergyBurned
        self.totalDistance = totalDistance
        self.statistics = statistics
    }

    // MARK: - Statistic Lookup

    public func statistic(for kind: WorkoutStatistics.Kind) -> WorkoutStatistics? {
        statistics.first { $0.kind == kind }
    }

    // MARK: - Per-Workout Summaries

    var validDuration: TimeInterval? {
        validMeasurement(duration)
    }

    /// Active energy in kilocalories. Prefers the first usable child statistic, then
    /// falls back to the total written on the workout element.
    public var activeEnergyKilocalories: Double? {
        summaryValue(for: .activeEnergy, value: \.sumKilocalories) ?? validMeasurement(totalEnergyBurned)
    }

    /// Basal energy in kilocalories, when present.
    public var basalEnergyKilocalories: Double? {
        summaryValue(for: .basalEnergy, value: \.sumKilocalories)
    }

    /// Distance in metres. Prefers the first usable walking or running distance
    /// statistic, then the first usable cycling statistic, then the workout total.
    public var distanceMetres: Double? {
        if let value = summaryValue(for: .distanceWalkingRunning, value: \.sumMetres) { return value }
        if let value = summaryValue(for: .distanceCycling, value: \.sumMetres) { return value }
        return validMeasurement(totalDistance)
    }

    /// Distance in kilometres, when a distance is available.
    public var distanceKilometres: Double? {
        distanceMetres.map { $0 / 1000 }
    }

    /// Average heart rate in beats per minute. Requires count/min or an omitted unit.
    public var averageHeartRate: Double? {
        summaryValue(for: .heartRate, unit: "count/min", value: \.average)
    }

    /// Minimum heart rate in beats per minute. Requires count/min or an omitted unit.
    public var minimumHeartRate: Double? {
        summaryValue(for: .heartRate, unit: "count/min", value: \.minimum)
    }

    /// Maximum heart rate in beats per minute. Requires count/min or an omitted unit.
    public var maximumHeartRate: Double? {
        summaryValue(for: .heartRate, unit: "count/min", value: \.maximum)
    }

    /// Step count summed over the workout. Requires count or an omitted unit.
    public var stepCount: Double? {
        summaryValue(for: .stepCount, unit: "count", value: \.sum)
    }

    // MARK: - Summary Selection

    /// Select each metric independently without changing raw statistic lookup.
    private func summaryValue(
        for kind: WorkoutStatistics.Kind,
        unit: String? = nil,
        value: (WorkoutStatistics) -> Double?
    ) -> Double? {
        for statistic in statistics where statistic.kind == kind {
            if let unit, let actualUnit = statistic.unit, actualUnit.lowercased() != unit { continue }
            if let result = validMeasurement(value(statistic)) { return result }
        }
        return nil
    }

    private func validMeasurement(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }
}
