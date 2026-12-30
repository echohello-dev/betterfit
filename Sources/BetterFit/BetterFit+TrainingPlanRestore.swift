import Foundation

// MARK: - Training Plan Restore

extension BetterFit {
    /// Makes the onboarding setup's plan active. A saved copy is reused, so relaunches keep its
    /// ID and any adaptations; a plan is only built and saved when none exists.
    @MainActor
    public func restoreTrainingPlan(from defaults: UserDefaults = .standard) async {
        guard var setup = TrainingSetupPreferences.load(from: defaults) else { return }

        let savedPlans = try? await persistenceService.getPlans()
        let saved: TrainingPlan? =
            if let planID = setup.planID {
                savedPlans?.last { $0.id == planID }
            } else {
                // Setups stored before `planID` existed: their plans share the start date.
                savedPlans?.last { $0.createdDate == setup.startDate }
            }
        let plan = saved ?? setup.makeTrainingPlan(createdDate: setup.startDate ?? .now)

        if planManager.getAllPlans().contains(where: { $0.id == plan.id }) {
            planManager.updatePlan(plan)
        } else {
            planManager.addPlan(plan)
        }
        planManager.setActivePlan(plan.id)

        // Saved plans that could not be read must not be overwritten or re-identified.
        guard savedPlans != nil else { return }
        if setup.planID != plan.id {
            setup.planID = plan.id
            setup.save(to: defaults)
        }
        if saved == nil {
            try? await persistenceService.savePlan(plan)
        }
    }
}
