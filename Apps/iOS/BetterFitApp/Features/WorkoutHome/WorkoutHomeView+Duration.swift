// MARK: - Setup Duration Bridge

// Guided onboarding (#160) exposes the chosen session length on the plan manager and
// each plan day. A type's own member satisfies these requirements; until it exists the
// defaults report no target, so Home never keeps a second copy of the setting.

protocol SetupDurationProviding {
    var configuredDurationMinutes: Int? { get }
}

extension SetupDurationProviding {
    var configuredDurationMinutes: Int? { nil }
}

extension WorkoutPlanManager: SetupDurationProviding {}

protocol SessionDurationTargeting {
    var targetDurationMinutes: Int? { get set }
}

extension SessionDurationTargeting {
    var targetDurationMinutes: Int? {
        get { nil }
        set { _ = newValue }
    }
}

extension WorkoutPlanDay: SessionDurationTargeting {}

// MARK: - Session Length

extension WorkoutHomeView {
    /// The length chosen during setup, or an estimate from the exercise count.
    func sessionMinutes(exerciseCount: Int) -> Int {
        planManager?.configuredDurationMinutes ?? max(20, exerciseCount * 6)
    }
}
