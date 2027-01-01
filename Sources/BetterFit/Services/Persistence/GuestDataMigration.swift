import Foundation

/// Standalone sign-in flow. Guest onboarding preferences and their plan stay on the device.
public enum GuestDataMigration {
    @MainActor
    public static func copy(
        from defaults: UserDefaults,
        to destination: PersistenceProtocol,
        isCurrentAccount: () -> Bool
    ) async throws {
        let guest = LocalPersistenceService(userDefaults: defaults)
        let workouts = try await guest.getWorkouts()
        guard !workouts.isEmpty else { return }
        let guestPlanID = TrainingSetupPreferences.load(from: defaults, scope: .guest)?.planID

        // Recovery and streak describe the entire guest history. Stop before copying
        // them if even one workout fails, including after a partial import.
        func write(_ operation: () async throws -> Void) async throws {
            try Task.checkCancellation()
            guard isCurrentAccount() else { throw CancellationError() }
            try await operation()
        }

        for workout in workouts {
            try await write { try await destination.saveWorkout(workout) }
        }
        for template in try await guest.getTemplates() {
            try await write { try await destination.saveTemplate(template) }
        }
        for plan in try await guest.getPlans() where plan.id != guestPlanID {
            try await write { try await destination.savePlan(plan) }
        }
        if let profile = try await guest.getUserProfile() {
            try await write { try await destination.saveUserProfile(profile) }
        }
        if let recovery = try await guest.getBodyMapRecovery() {
            try await write { try await destination.saveBodyMapRecovery(recovery) }
        }
        let streak = try await guest.getStreakData()
        try await write {
            try await destination.saveStreakData(
                currentStreak: streak.currentStreak,
                longestStreak: streak.longestStreak,
                lastWorkoutDate: streak.lastWorkoutDate
            )
        }
    }
}
