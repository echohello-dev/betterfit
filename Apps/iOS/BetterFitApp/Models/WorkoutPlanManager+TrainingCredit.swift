import BetterFit
import Foundation

extension WorkoutPlanManager {
    /// Marks the workout's plan day as completed only when the session earned training credit.
    ///
    /// Set-based workouts finished with zero logged sets do not mark the plan day complete;
    /// non-set modalities and set-based workouts with at least one logged set do.
    func markDayCompleted(for workout: Workout) {
        guard workout.earnsTrainingCredit else { return }
        markDayCompleted(workout.date)
    }
}
