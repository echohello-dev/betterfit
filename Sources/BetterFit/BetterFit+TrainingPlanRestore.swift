import Foundation

// MARK: - Training Plan Restore

extension BetterFit {
    /// Makes the active scope's training plan active. A saved copy is reused, so relaunches keep
    /// its ID and any adaptations. A plan is only created and saved when preferences exist for
    /// `scope`, preventing guest setup from leaking into a signed-in account.
    ///
    /// Pass `shouldApply` when the caller may switch accounts or replace this `BetterFit`
    /// instance while `getPlans()` is in flight; returning `false` aborts activation and writes.
    @MainActor
    public func restoreTrainingPlan(
        from defaults: UserDefaults = .standard,
        scope: TrainingSetupScope = .guest,
        shouldApply: @MainActor () -> Bool = { true }
    ) async {
        await initialLoad?.value
        guard shouldApply() else { return }
        let savedPlans = try? await persistenceService.getPlans()
        guard shouldApply() else { return }

        guard var setup = TrainingSetupPreferences.load(from: defaults, scope: scope) else {
            if let savedPlans, let existing = Self.preferredPlan(in: savedPlans) {
                activatePlan(existing)
            }
            return
        }

        let saved: TrainingPlan? =
            if let savedPlans {
                if let planID = setup.planID {
                    Self.preferredPlan(in: savedPlans.filter { $0.id == planID })
                } else {
                    // Setups stored before `planID` existed: their plans share the start date.
                    Self.preferredPlan(in: savedPlans.filter { $0.createdDate == setup.startDate })
                }
            } else {
                nil
            }
        let generated = setup.makeTrainingPlan(createdDate: setup.startDate ?? .now)
        var plan = saved ?? generated
        let repair = plan.weeks.count == generated.weeks.count && plan.weeks.allSatisfy { $0.workouts.isEmpty }
        if repair {
            for index in plan.weeks.indices {
                plan.weeks[index].workouts = generated.weeks[index].workouts
            }
        }
        registerSessions(for: plan, setup: setup)

        activatePlan(plan)

        // Saved plans that could not be read must not be overwritten or re-identified.
        guard savedPlans != nil else { return }
        if setup.planID != plan.id {
            setup.planID = plan.id
            setup.save(to: defaults, scope: scope)
        }
        if saved == nil || repair {
            try? await persistenceService.savePlan(plan)
        }
    }

    private func registerSessions(for plan: TrainingPlan, setup: TrainingSetupPreferences) {
        let equipment = Set(Equipment.allCases.filter(equipmentSwapManager.isAvailable))
        for (index, week) in plan.weeks.enumerated() {
            for (id, kind) in zip(week.workouts, setup.sessions(weekIndex: index)) {
                guard templateManager.getTemplate(id: id) == nil else { continue }
                let exercises = setup.prescribeExercises(for: kind, equipment: equipment).map { item in
                    TemplateExercise(
                        exercise: Exercise(
                            name: item.name,
                            equipmentRequired: item.equipmentRequired,
                            muscleGroups: item.muscleGroups.compactMap { MuscleGroup(rawValue: $0.lowercased()) }
                        ),
                        targetSets: Array(repeating: TargetSet(reps: setup.targetReps), count: item.sets),
                        restTime: TimeInterval(item.restSeconds)
                    )
                }
                templateManager.addTemplate(WorkoutTemplate(id: id, name: kind.rawValue, exercises: exercises))
            }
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

    /// Deterministic newest-plan selector for unordered backends (e.g. Postgres `select()`):
    /// newest `createdDate`, then progressed/adapted state, then stable UUID tie-break.
    private static func preferredPlan(in plans: [TrainingPlan]) -> TrainingPlan? {
        plans.max { lhs, rhs in
            if lhs.createdDate != rhs.createdDate {
                return lhs.createdDate < rhs.createdDate
            }
            if lhs.currentWeek != rhs.currentWeek {
                return lhs.currentWeek < rhs.currentWeek
            }
            if lhs.aiAdapted != rhs.aiAdapted {
                return !lhs.aiAdapted && rhs.aiAdapted
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
