import Foundation

/// Manages body map recovery view
public class BodyMapManager {
    private var recoveryMap: BodyMapRecovery
    private var manualReadiness: [BodyRegion: Double] = [:]
    private let now: () -> Date
    private let recoveryLock = NSLock()
    private var restorationActivity: [(workout: Workout, date: Date)]?
    
    public init(
        recoveryMap: BodyMapRecovery = BodyMapRecovery(),
        now: @escaping () -> Date = Date.init
    ) {
        self.recoveryMap = recoveryMap
        self.now = now
    }
    
    /// Get a current snapshot without changing the stored recovery baseline.
    public func getRecoveryMap() -> BodyMapRecovery {
        recoveryLock.withLock {
            var updatedMap = recoveryMap
            updatedMap.updateRecovery(asOf: now())
            for (region, percentage) in manualReadiness {
                updatedMap.regions[region] = Self.status(forReadiness: percentage)
            }
            return updatedMap
        }
    }

    func restore(_ recovery: BodyMapRecovery) {
        recoveryLock.withLock {
            recoveryMap = recovery
            manualReadiness.removeAll()
        }
    }

    func beginRestoration() {
        recoveryLock.withLock { restorationActivity = [] }
    }

    func finishRestoration(_ baseline: BodyMapRecovery?) {
        recoveryLock.withLock {
            guard let activity = restorationActivity else { return }
            restorationActivity = nil
            guard let baseline else { return }
            recoveryMap = baseline
            for event in activity {
                let date = max(event.date, recoveryMap.lastUpdated)
                recoveryMap.updateRecovery(asOf: date)
                recoveryMap.recordWorkout(event.workout, at: date)
            }
        }
    }

    /// Record workout to update recovery map
    public func recordWorkout(_ workout: Workout) {
        recoveryLock.withLock {
            let date = now()
            restorationActivity?.append((workout, date))
            recoveryMap.updateRecovery(asOf: date)
            recoveryMap.recordWorkout(workout, at: date)
            for exercise in workout.creditedExercises {
                for group in exercise.exercise.muscleGroups {
                    if let region = BodyRegion(rawValue: group.bodyMapRegion) {
                        manualReadiness.removeValue(forKey: region)
                    }
                }
            }
        }
    }
    
    // MARK: - Manual Override

    /// Manually set a region's readiness (0...100). Stores the exact
    /// percentage so the override does not snap to a coarse status, and maps
    /// it to the nearest `RecoveryStatus` for colour/status consumers.
    public func setManualRecovery(for region: BodyRegion, percentage: Double) {
        recoveryLock.withLock {
            let clamped = min(100, max(0, percentage))
            manualReadiness[region] = clamped
            recoveryMap.updateRecovery(asOf: now())
            recoveryMap.regions[region] = Self.status(forReadiness: clamped)
        }
    }

    /// Exact readiness for a region: the manual override when set, otherwise
    /// the status-based percentage from the current recovery snapshot.
    public func readinessPercentage(for region: BodyRegion) -> Double {
        recoveryLock.withLock {
            if let manual = manualReadiness[region] { return manual }
            var updatedMap = recoveryMap
            updatedMap.updateRecovery(asOf: now())
            return updatedMap.readinessPercentage(for: region)
        }
    }

    static func status(forReadiness percentage: Double) -> RecoveryStatus {
        switch percentage {
        case 75...: return .recovered
        case 50...: return .slightlyFatigued
        case 25...: return .fatigued
        default: return .sore
        }
    }

    /// Get recovery status for a specific region
    public func getRecoveryStatus(for region: BodyRegion) -> RecoveryStatus {
        getRecoveryMap().regions[region] ?? .recovered
    }
    
    /// Check if region is ready for training
    public func isReadyForTraining(region: BodyRegion) -> Bool {
        let status = getRecoveryStatus(for: region)
        return status == .recovered || status == .slightlyFatigued
    }
    
    /// Get recommended exercises based on recovery status
    public func getRecommendedExercises(
        available: [Exercise],
        avoidSoreRegions: Bool = true
    ) -> [Exercise] {
        let updatedMap = getRecoveryMap()
        
        return available.filter { exercise in
            let muscleGroups = exercise.muscleGroups
            let regions = muscleGroups.map { BodyRegion(rawValue: $0.bodyMapRegion) ?? .other }
            
            // Check if any targeted region is too sore
            let hasSoreRegion = regions.contains { region in
                let status = updatedMap.regions[region] ?? .recovered
                return status == .sore
            }
            
            return !avoidSoreRegions || !hasSoreRegion
        }
    }
    
    /// Get overall recovery percentage, using exact manual readiness where set.
    public func getOverallRecoveryPercentage() -> Double {
        let updatedMap = getRecoveryMap()
        guard !updatedMap.regions.isEmpty else { return 100.0 }
        let manual = recoveryLock.withLock { manualReadiness }
        let total = updatedMap.regions.reduce(0.0) { sum, pair in
            sum + (manual[pair.key] ?? pair.value.recoveryScore * 100)
        }
        return total / Double(updatedMap.regions.count)
    }

    /// Reset recovery map, clearing any manual overrides.
    public func reset() {
        recoveryLock.withLock {
            recoveryMap = BodyMapRecovery(lastUpdated: now())
            manualReadiness.removeAll()
            restorationActivity?.removeAll()
        }
    }
}

extension RecoveryStatus {
    /// Get recovery score (0-1) for overall calculation
    var recoveryScore: Double {
        switch self {
        case .recovered: return 1.0
        case .slightlyFatigued: return 0.75
        case .fatigued: return 0.5
        case .sore: return 0.25
        }
    }
}

// MARK: - Status-Based Readiness

extension BodyMapRecovery {
    /// Status-based readiness percentage (0...100) for a region.
    /// Regions with no recorded fatigue read as fully recovered.
    public func readinessPercentage(for region: BodyRegion) -> Double {
        (regions[region] ?? .recovered).recoveryScore * 100
    }
}
