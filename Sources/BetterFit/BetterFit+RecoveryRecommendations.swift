import Foundation

extension BetterFit {
    // MARK: - Recovery Recommendations

    /// Adapt the first planned workout away from regions trained in the supplied
    /// inclusive history window. The caller chooses the cutoff, defining which
    /// recent regions to avoid without imposing a rest-duration policy.
    /// Equipment swaps run first. Recovery replacements use the first catalogue
    /// exercise with known muscles, available equipment and no avoided region.
    /// Unmatched entries, targets and stored plans/templates stay unchanged.
    /// Supply a catalogue suitable for substitution; loads are not recalculated.
    public func getRecommendedWorkout(
        from catalogue: [Exercise],
        avoidingRegionsTrainedSince cutoff: Date,
        asOf date: Date = Date()
    ) -> Workout? {
        guard var workout = getRecommendedWorkout(from: catalogue) else { return nil }

        let recentWorkouts = getWorkoutHistory().filter { $0.date >= cutoff && $0.date <= date }
        let avoidedRegions = Set(recentWorkouts.flatMap { session in
            session.completedExercises.flatMap { $0.exercise.muscleGroups.map(\.bodyMapRegion) }
        })
        guard !avoidedRegions.isEmpty else { return workout }

        let alternatives = catalogue.filter { candidate in
            !candidate.muscleGroups.isEmpty
                && equipmentSwapManager.isAvailable(candidate.equipmentRequired)
                && avoidedRegions.isDisjoint(with: candidate.muscleGroups.map(\.bodyMapRegion))
        }

        for index in workout.exercises.indices {
            let exercise = workout.exercises[index].exercise
            if !avoidedRegions.isDisjoint(with: exercise.muscleGroups.map(\.bodyMapRegion)),
               let alternative = alternatives.first(where: { $0.id != exercise.id }) {
                workout.exercises[index].exercise = alternative
            }
        }
        return workout
    }
}
