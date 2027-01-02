// MARK: - Session Length

extension WorkoutHomeView {
    /// The length chosen during setup, or an estimate from the exercise count.
    func sessionMinutes(exerciseCount: Int) -> Int {
        planManager?.configuredDurationMinutes ?? max(20, exerciseCount * 6)
    }
}
