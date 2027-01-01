import Foundation

// MARK: - Exercise Prescription

extension TrainingSetupPreferences {
    /// Prescribes a balanced, non-empty set of exercises matching session focus, equipment, goal,
    /// experience level, and target workout duration.
    public func prescribeExercises(
        for kind: PlannedSessionKind,
        equipment rawEquipment: Set<Equipment>
    ) -> [OnboardingPrescribedExercise] {
        let available = Self.sanitizedEquipment(rawEquipment)
        let targetCount = durationOption.exerciseCount(for: experience)
        let picked = OnboardingStarterCatalogue.pick(
            groups: kind.movementGroups,
            equipment: available,
            targetCount: targetCount
        )
        let reps = String(targetReps)
        let restSeconds = Int(goal.restTime)

        return picked.enumerated().map { index, preset in
            let isPrimary = index < min(2, picked.count)
            let sets = experience.setsPerExercise(
                forDurationMinutes: workoutDurationMinutes,
                isPrimary: isPrimary
            )
            return OnboardingPrescribedExercise(
                name: preset.name,
                group: preset.group,
                sets: sets,
                reps: reps,
                muscleGroups: preset.muscles,
                equipmentRequired: preset.equipment,
                restSeconds: restSeconds
            )
        }
    }
}

// MARK: - Starter Exercise Catalogue

enum OnboardingStarterCatalogue {
    struct StarterMovement {
        let name: String
        let group: OnboardingMovementGroup
        let equipment: Equipment
        let muscles: [String]

        init(
            _ name: String,
            _ group: OnboardingMovementGroup,
            _ equipment: Equipment,
            muscles: [String]
        ) {
            self.name = name
            self.group = group
            self.equipment = equipment
            self.muscles = muscles
        }
    }

    static func pick(
        groups: [OnboardingMovementGroup],
        equipment: Set<Equipment>,
        targetCount: Int
    ) -> [StarterMovement] {
        var selected: [StarterMovement] = []
        var usedNames: Set<String> = []

        func appendMatching(group: OnboardingMovementGroup, allowed: Set<Equipment>, limit: Int) {
            guard limit > 0 else { return }
            var added = 0
            for candidate in movements where candidate.group == group && allowed.contains(candidate.equipment) {
                guard added < limit else { break }
                let key = candidate.name.lowercased()
                guard usedNames.insert(key).inserted else { continue }
                selected.append(candidate)
                added += 1
            }
        }

        let perGroupInitial = max(1, targetCount / max(1, groups.count))
        for group in groups {
            let before = selected.count
            appendMatching(group: group, allowed: equipment, limit: perGroupInitial)
            if selected.count == before {
                appendMatching(group: group, allowed: [.bodyweight], limit: 1)
            }
        }

        fillRemaining(
            groups: groups,
            equipment: equipment,
            targetCount: targetCount,
            currentCount: { selected.count },
            append: appendMatching
        )

        return Array(selected.prefix(targetCount))
    }

    private static func fillRemaining(
        groups: [OnboardingMovementGroup],
        equipment: Set<Equipment>,
        targetCount: Int,
        currentCount: () -> Int,
        append: (OnboardingMovementGroup, Set<Equipment>, Int) -> Void
    ) {
        // One movement per group per pass, so no group absorbs the whole remainder.
        func roundRobin(_ groups: [OnboardingMovementGroup], _ allowed: Set<Equipment>) {
            var previousCount = -1
            while currentCount() < targetCount, currentCount() > previousCount {
                previousCount = currentCount()
                for group in groups where currentCount() < targetCount {
                    append(group, allowed, 1)
                }
            }
        }

        roundRobin(groups, equipment)
        if currentCount() < targetCount {
            append(.core, equipment, 1)
        }
        roundRobin(groups + [.core], [.bodyweight])
    }

    /// Balanced exercise catalogue covering every `Equipment` type across legs, push, pull, and core,
    /// using names aligned with `ExerciseTemplate` and bundled `ExerciseDemoCatalog` where available.
    static let movements: [StarterMovement] = [
        // Legs (Goblet squat first for full-gym/dumbbell; Bodyweight squat first for bodyweight-only)
        .init("Goblet squat", .legs, .dumbbell, muscles: ["Quads", "Glutes"]),
        .init("Bodyweight squat", .legs, .bodyweight, muscles: ["Quads", "Glutes"]),
        .init("Back squat", .legs, .barbell, muscles: ["Quads", "Glutes"]),
        .init("Romanian deadlift", .legs, .barbell, muscles: ["Hamstrings", "Glutes"]),
        .init("Trap bar deadlift", .legs, .barbell, muscles: ["Quads", "Glutes"]),
        .init("Barbell hip thrust", .legs, .barbell, muscles: ["Glutes", "Hamstrings"]),
        .init("Leg press", .legs, .machine, muscles: ["Quads", "Glutes"]),
        .init("Leg curl", .legs, .machine, muscles: ["Hamstrings"]),
        .init("Leg extension", .legs, .machine, muscles: ["Quads"]),
        .init("Seated calf raise", .legs, .machine, muscles: ["Calves"]),
        .init("Kettlebell deadlift", .legs, .kettlebell, muscles: ["Hamstrings", "Glutes"]),
        .init("Kettlebell swing", .legs, .kettlebell, muscles: ["Glutes", "Hamstrings"]),
        .init("Kettlebell goblet squat", .legs, .kettlebell, muscles: ["Quads", "Glutes"]),
        .init("Dumbbell reverse lunge", .legs, .dumbbell, muscles: ["Quads", "Glutes"]),
        .init("Dumbbell Bulgarian split squat", .legs, .dumbbell, muscles: ["Quads", "Glutes"]),
        .init("Cable pull-through", .legs, .cable, muscles: ["Glutes", "Hamstrings"]),
        .init("Cable goblet squat", .legs, .cable, muscles: ["Quads", "Glutes"]),
        .init("Banded squat", .legs, .bands, muscles: ["Quads", "Glutes"]),
        .init("Banded glute bridge", .legs, .bands, muscles: ["Glutes", "Hamstrings"]),
        .init("Forward lunge", .legs, .bodyweight, muscles: ["Quads", "Glutes"]),
        .init("Glute bridge", .legs, .bodyweight, muscles: ["Glutes", "Hamstrings"]),
        .init("Calf raise", .legs, .bodyweight, muscles: ["Calves"]),
        .init("Suspension squat", .legs, .other, muscles: ["Quads", "Glutes"]),
        .init("Sled push", .legs, .other, muscles: ["Quads", "Glutes"]),

        // Push
        .init("Bench press", .push, .barbell, muscles: ["Chest", "Triceps"]),
        .init("Overhead press", .push, .barbell, muscles: ["Shoulders", "Triceps"]),
        .init("Incline dumbbell press", .push, .dumbbell, muscles: ["Chest", "Shoulders"]),
        .init("Seated dumbbell shoulder press", .push, .dumbbell, muscles: ["Shoulders", "Triceps"]),
        .init("Dumbbell bench press", .push, .dumbbell, muscles: ["Chest", "Triceps"]),
        .init("Dumbbell tricep extension", .push, .dumbbell, muscles: ["Triceps"]),
        .init("Machine chest press", .push, .machine, muscles: ["Chest", "Triceps"]),
        .init("Machine shoulder press", .push, .machine, muscles: ["Shoulders", "Triceps"]),
        .init("Cable tricep pushdown", .push, .cable, muscles: ["Triceps"]),
        .init("Cable fly", .push, .cable, muscles: ["Chest"]),
        .init("Cable chest press", .push, .cable, muscles: ["Chest", "Triceps"]),
        .init("Kettlebell overhead press", .push, .kettlebell, muscles: ["Shoulders", "Triceps"]),
        .init("Kettlebell floor press", .push, .kettlebell, muscles: ["Chest", "Triceps"]),
        .init("Band chest press", .push, .bands, muscles: ["Chest", "Triceps"]),
        .init("Band overhead press", .push, .bands, muscles: ["Shoulders", "Triceps"]),
        .init("Push-up", .push, .bodyweight, muscles: ["Chest", "Triceps"]),
        .init("Tricep dips", .push, .other, muscles: ["Triceps", "Chest"]),
        .init("Pike push-up", .push, .bodyweight, muscles: ["Shoulders", "Triceps"]),
        .init("Suspension chest press", .push, .other, muscles: ["Chest", "Triceps"]),

        // Pull
        .init("Barbell row", .pull, .barbell, muscles: ["Back", "Biceps"]),
        .init("Deadlift", .pull, .barbell, muscles: ["Back", "Hamstrings", "Glutes"]),
        .init("Barbell curl", .pull, .barbell, muscles: ["Biceps"]),
        .init("Dumbbell row", .pull, .dumbbell, muscles: ["Back", "Biceps"]),
        .init("Seated dumbbell curl", .pull, .dumbbell, muscles: ["Biceps"]),
        .init("Dumbbell rear delt raise", .pull, .dumbbell, muscles: ["Shoulders", "Back"]),
        .init("Lat pulldown", .pull, .cable, muscles: ["Lats", "Biceps"]),
        .init("Seated cable row", .pull, .cable, muscles: ["Back", "Biceps"]),
        .init("Cable face pull", .pull, .cable, muscles: ["Shoulders", "Traps"]),
        .init("Machine row", .pull, .machine, muscles: ["Back", "Biceps"]),
        .init("Machine pulldown", .pull, .machine, muscles: ["Lats", "Biceps"]),
        .init("Kettlebell row", .pull, .kettlebell, muscles: ["Back", "Biceps"]),
        .init("Kettlebell high pull", .pull, .kettlebell, muscles: ["Back", "Shoulders"]),
        .init("Resistance band row", .pull, .bands, muscles: ["Back", "Biceps"]),
        .init("Band pull-apart", .pull, .bands, muscles: ["Shoulders", "Back"]),
        .init("Pull-up", .pull, .other, muscles: ["Lats", "Biceps"]),
        .init("Chin-up", .pull, .other, muscles: ["Lats", "Biceps"]),
        .init("Prone Y raise", .pull, .bodyweight, muscles: ["Back", "Shoulders"]),
        .init("Reverse snow angel", .pull, .bodyweight, muscles: ["Back", "Shoulders"]),
        .init("Prone T raise", .pull, .bodyweight, muscles: ["Back", "Shoulders"]),
        .init("Superman pull", .pull, .bodyweight, muscles: ["Back", "Lats"]),
        .init("Suspension row", .pull, .other, muscles: ["Back", "Biceps"]),

        // Core
        .init("Cable crunch", .core, .cable, muscles: ["Abs"]),
        .init("Cable wood chop", .core, .cable, muscles: ["Obliques", "Abs"]),
        .init("Farmer's carry", .core, .dumbbell, muscles: ["Forearms", "Traps"]),
        .init("Kettlebell suitcase carry", .core, .kettlebell, muscles: ["Obliques", "Abs"]),
        .init("Banded Pallof press", .core, .bands, muscles: ["Obliques", "Abs"]),
        .init("Plank", .core, .bodyweight, muscles: ["Abs"]),
        .init("Hanging leg raise", .core, .other, muscles: ["Abs"]),
        .init("Dead bug", .core, .bodyweight, muscles: ["Abs"])
    ]
}
