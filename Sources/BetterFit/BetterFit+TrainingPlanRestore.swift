import Foundation

// MARK: - Training Plan Restore

extension BetterFit {
    /// Makes the active scope's training plan active. A saved copy is reused, so relaunches keep
    /// its ID and any adaptations. A plan is only created and saved when preferences exist for
    /// `scope`, preventing guest setup from leaking into a signed-in account.
    @MainActor
    public func restoreTrainingPlan(
        from defaults: UserDefaults = .standard,
        scope: TrainingSetupScope = .guest
    ) async {
        let savedPlans = try? await persistenceService.getPlans()
        guard var setup = TrainingSetupPreferences.load(from: defaults, scope: scope) else {
            if let existing = savedPlans?.last {
                activatePlan(existing)
            }
            return
        }

        let saved: TrainingPlan? =
            if let planID = setup.planID {
                savedPlans?.last { $0.id == planID }
            } else {
                // Setups stored before `planID` existed: their plans share the start date.
                savedPlans?.last { $0.createdDate == setup.startDate }
            }
        let plan = saved ?? setup.makeTrainingPlan(createdDate: setup.startDate ?? .now)

        activatePlan(plan)

        // Saved plans that could not be read must not be overwritten or re-identified.
        guard savedPlans != nil else { return }
        if setup.planID != plan.id {
            setup.planID = plan.id
            setup.save(to: defaults, scope: scope)
        }
        if saved == nil {
            try? await persistenceService.savePlan(plan)
        }
    }

    private func activatePlan(_ plan: TrainingPlan) {
        if planManager.getAllPlans().contains(where: { $0.id == plan.id }) {
            planManager.updatePlan(plan)
        } else {
            planManager.addPlan(plan)
        }
        planManager.setActivePlan(plan.id)
    }
}
