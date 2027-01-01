import Foundation

/// Manages body map recovery view
public class BodyMapManager {
    private var recoveryMap: BodyMapRecovery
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
            return updatedMap
        }
    }
    
    func restore(_ recovery: BodyMapRecovery) { recoveryLock.withLock { recoveryMap = recovery } }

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
    
    /// Get overall recovery percentage
    public func getOverallRecoveryPercentage() -> Double {
        let updatedMap = getRecoveryMap()
        
        guard !updatedMap.regions.isEmpty else { return 100.0 }
        
        let totalScore = updatedMap.regions.values.reduce(0.0) { total, status in
            total + status.recoveryScore
        }
        
        return (totalScore / Double(updatedMap.regions.count)) * 100
    }
    
    /// Reset recovery map
    public func reset() {
        recoveryLock.withLock {
            recoveryMap = BodyMapRecovery(lastUpdated: now())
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
