import Foundation

/// AI service for adaptive training plan adjustments
public class AIAdaptationService {
    
    public init() {}
    
    /// Analyze workout performance and suggest adaptations
    public func analyzePerformance(
        workouts: [Workout],
        currentPlan: TrainingPlan
    ) -> [Adaptation] {
        var adaptations: [Adaptation] = []
        
        // Analyze completion rate
        let completionRate = calculateCompletionRate(workouts: workouts)
        if completionRate < 0.7 {
            adaptations.append(.reduceVolume(percentage: 15))
        } else if completionRate > 0.95 {
            adaptations.append(.increaseVolume(percentage: 10))
        }
        
        // Analyze progressive overload
        let isProgressing = checkProgressiveOverload(workouts: workouts)
        if !isProgressing {
            adaptations.append(.adjustIntensity(change: 5))
        }
        
        // Check for plateau
        if detectPlateauPhase(workouts: workouts) {
            adaptations.append(.deloadWeek)
        }
        
        return adaptations
    }
    
    /// Calculate workout completion rate
    private func calculateCompletionRate(workouts: [Workout]) -> Double {
        guard !workouts.isEmpty else { return 0 }
        let completedSets = workouts.flatMap { $0.exercises }.flatMap { $0.sets }.filter { $0.isCompleted }.count
        let totalSets = workouts.flatMap { $0.exercises }.flatMap { $0.sets }.count
        return totalSets > 0 ? Double(completedSets) / Double(totalSets) : 0
    }
    
    /// Check if user is achieving progressive overload
    private func checkProgressiveOverload(workouts: [Workout]) -> Bool {
        guard workouts.count >= 2 else { return true }
        
        // Compare recent workouts
        let recentWorkouts = Array(workouts.suffix(4))
        let volumes = recentWorkouts.map { calculateVolume($0) }
        
        // Check if generally trending upward
        return volumes.last ?? 0 > volumes.first ?? 0
    }
    
    /// Calculate total volume of a workout (completed sets only when any set is completed)
    private func calculateVolume(_ workout: Workout) -> Double {
        return workout.exercises.reduce(0.0) { total, exercise in
            let completedSets = exercise.sets.filter(\.isCompleted)
            let relevantSets = completedSets.isEmpty ? exercise.sets : completedSets
            let exerciseVolume = relevantSets.reduce(0.0) { setTotal, set in
                let weight = set.weight ?? 0
                guard weight.isFinite, weight >= 0, set.reps > 0 else { return setTotal }
                return setTotal + (Double(set.reps) * weight)
            }
            return total + exerciseVolume
        }
    }
    
    /// Detect if user is in a plateau phase
    private func detectPlateauPhase(workouts: [Workout]) -> Bool {
        guard workouts.count >= 4 else { return false }
        
        let recentWorkouts = Array(workouts.suffix(4))
        let volumes = recentWorkouts.map { calculateVolume($0) }
        
        // Check if volumes are stagnant
        let maxVolume = volumes.max() ?? 0
        let minVolume = volumes.min() ?? 0
        let variance = maxVolume - minVolume
        
        return variance < (maxVolume * 0.05) // Less than 5% variance
    }
    
    /// Apply adaptations to a training plan
    public func applyAdaptations(
        _ adaptations: [Adaptation],
        to plan: inout TrainingPlan
    ) {
        for adaptation in adaptations {
            switch adaptation {
            case .reduceVolume(let percentage):
                // Reduce sets in plan
                reducePlanVolume(plan: &plan, by: percentage)
            case .increaseVolume(let percentage):
                // Add sets in plan
                increasePlanVolume(plan: &plan, by: percentage)
            case .adjustIntensity(let change):
                // Adjust weights
                adjustPlanIntensity(plan: &plan, by: change)
            case .deloadWeek:
                // Insert deload week
                insertDeloadWeek(plan: &plan)
            }
        }
        
        plan.aiAdapted = true
    }
    
    private func reducePlanVolume(plan: inout TrainingPlan, by percentage: Int) {
        // Implementation would reduce number of sets
    }
    
    private func increasePlanVolume(plan: inout TrainingPlan, by percentage: Int) {
        // Implementation would add sets
    }
    
    private func adjustPlanIntensity(plan: inout TrainingPlan, by change: Int) {
        // Implementation would adjust weights
    }
    
    private func insertDeloadWeek(plan: inout TrainingPlan) {
        // Implementation would add a lighter week
    }

    // MARK: - Progressive Overload Prescription

    /// Compute the recommended next-session load and rep target for an exercise
    /// based on completed history, training goal, and gym weight increment.
    public func recommendNextTarget(
        for exerciseName: String,
        in workouts: [Workout],
        goal: TrainingGoal = .hypertrophy,
        weightIncrementKg: Double = 2.5
    ) -> ProgressiveOverloadRecommendation? {
        let normalized = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }

        let matchingSessions: [(date: Date, exercise: WorkoutExercise)] = workouts
            .sorted { $0.date < $1.date }
            .compactMap { workout in
                guard let match = workout.exercises.first(where: {
                    $0.exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
                        && $0.sets.contains(where: \.isCompleted)
                }) else {
                    return nil
                }
                return (workout.date, match)
            }

        guard let latest = matchingSessions.last else { return nil }
        let completedSets = latest.exercise.sets.filter(\.isCompleted)
        guard !completedSets.isEmpty else { return nil }

        let increment = weightIncrementKg.isFinite && weightIncrementKg > 0 ? weightIncrementKg : 2.5
        let bestWeightedSet = completedSets
            .filter { ($0.weight ?? 0).isFinite && ($0.weight ?? 0) > 0 }
            .max { ($0.weight ?? 0) < ($1.weight ?? 0) }
        let allPlannedCompleted = completedSets.count >= latest.exercise.sets.count
        let targetRepRange = goal.repRange

        guard let bestSet = bestWeightedSet, let lastWeight = bestSet.weight else {
            let bestReps = completedSets.map(\.reps).max() ?? targetRepRange.lowerBound
            let nextReps = allPlannedCompleted ? bestReps + 1 : bestReps
            return ProgressiveOverloadRecommendation(
                exerciseName: latest.exercise.exercise.name,
                recommendedWeightKg: nil,
                recommendedReps: nextReps,
                recommendedSets: completedSets.count,
                rationale: allPlannedCompleted
                    ? "Completed all bodyweight sets — add 1 rep next session"
                    : "Match \(bestReps) reps cleanly before progressing"
            )
        }

        // Detect stall across last 3 sessions at identical top weight without full completion
        let recentTopWeights = matchingSessions.suffix(3).compactMap { session in
            session.exercise.sets.filter(\.isCompleted).compactMap(\.weight).max()
        }
        let isStalled = recentTopWeights.count == 3
            && (recentTopWeights.max() ?? 0) - (recentTopWeights.min() ?? 0) < 0.01
            && !allPlannedCompleted

        if isStalled {
            let deloadRaw = lastWeight * 0.90
            let deloaded = max(increment, (deloadRaw / increment).rounded() * increment)
            return ProgressiveOverloadRecommendation(
                exerciseName: latest.exercise.exercise.name,
                recommendedWeightKg: deloaded,
                recommendedReps: targetRepRange.lowerBound,
                recommendedSets: completedSets.count,
                rationale: "Plateau detected across 3 sessions — deload 10% and rebuild"
            )
        }

        if allPlannedCompleted && bestSet.reps >= targetRepRange.upperBound {
            let nextWeight = ((lastWeight + increment) / increment).rounded() * increment
            return ProgressiveOverloadRecommendation(
                exerciseName: latest.exercise.exercise.name,
                recommendedWeightKg: nextWeight,
                recommendedReps: targetRepRange.lowerBound,
                recommendedSets: completedSets.count,
                rationale: "Hit top of rep range — increase load by \(increment) kg"
            )
        }

        if allPlannedCompleted {
            let nextReps = min(bestSet.reps + 1, targetRepRange.upperBound)
            return ProgressiveOverloadRecommendation(
                exerciseName: latest.exercise.exercise.name,
                recommendedWeightKg: lastWeight,
                recommendedReps: nextReps,
                recommendedSets: completedSets.count,
                rationale: "Solid completion — aim for +1 rep at current load"
            )
        }

        return ProgressiveOverloadRecommendation(
            exerciseName: latest.exercise.exercise.name,
            recommendedWeightKg: lastWeight,
            recommendedReps: bestSet.reps,
            recommendedSets: latest.exercise.sets.count,
            rationale: "Hold load until all planned sets are completed"
        )
    }
}

/// Fitbod-style progressive overload recommendation for an exercise's next session
public struct ProgressiveOverloadRecommendation: Equatable, Sendable {
    public let exerciseName: String
    public let recommendedWeightKg: Double?
    public let recommendedReps: Int
    public let recommendedSets: Int
    public let rationale: String

    public init(
        exerciseName: String,
        recommendedWeightKg: Double?,
        recommendedReps: Int,
        recommendedSets: Int,
        rationale: String
    ) {
        self.exerciseName = exerciseName
        self.recommendedWeightKg = recommendedWeightKg
        self.recommendedReps = recommendedReps
        self.recommendedSets = recommendedSets
        self.rationale = rationale
    }
}

/// Training plan adaptation suggestions
public enum Adaptation: Equatable {
    case reduceVolume(percentage: Int)
    case increaseVolume(percentage: Int)
    case adjustIntensity(change: Int)
    case deloadWeek
    
    public var description: String {
        switch self {
        case .reduceVolume(let percentage):
            return "Reduce training volume by \(percentage)%"
        case .increaseVolume(let percentage):
            return "Increase training volume by \(percentage)%"
        case .adjustIntensity(let change):
            return "Adjust intensity by \(change)%"
        case .deloadWeek:
            return "Schedule a deload week"
        }
    }
}
