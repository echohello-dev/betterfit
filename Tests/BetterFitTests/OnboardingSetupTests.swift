import BetterFit
import Foundation
import Testing

@Suite("OnboardingTrainingSetup")
struct OnboardingSetupTests {

    @Test("Default preferences provide valid, non-empty day-1 schedule and workout")
    func defaultsAreValid() {
        let setup = TrainingSetupPreferences()
        #expect(setup.goal == .generalFitness)
        #expect(setup.experience == .beginner)
        #expect(setup.isNewToTraining)
        #expect(setup.daysPerWeek == 3)
        #expect(setup.split == .fullBody)
        #expect(setup.workoutDurationMinutes == 45)
        #expect(setup.sessionKind(onDayOffset: 0) == .fullBody)

        let exercises = setup.prescribeExercises(
            for: setup.firstSessionKind,
            equipment: Set(Equipment.allCases)
        )
        #expect(!exercises.isEmpty)
        #expect(exercises.first?.name == "Goblet squat")
    }

    @Test("Every single-equipment choice produces a non-empty workout for every session kind")
    func singleEquipmentCoverage() {
        let setup = TrainingSetupPreferences(
            goal: .hypertrophy,
            experience: .intermediate,
            daysPerWeek: 4,
            split: .pushPullLegs,
            workoutDurationMinutes: 45
        )

        for equipment in Equipment.allCases {
            for kind in PlannedSessionKind.allCases {
                let exercises = setup.prescribeExercises(for: kind, equipment: [equipment])
                #expect(
                    !exercises.isEmpty,
                    "Expected exercises for \(kind.rawValue) with only \(equipment.rawValue)"
                )
                let primaryMatchCount = exercises.filter { $0.equipmentRequired == equipment }.count
                #expect(
                    primaryMatchCount >= 1,
                    "Expected at least one \(equipment.rawValue) exercise for \(kind.rawValue)"
                )
            }
        }
    }

    @Test("Plan Review counts only physical gear and uses the bodyweight fallback")
    func equipmentSummary() {
        let summary = TrainingSetupPreferences.equipmentSummary
        #expect(summary([]) == "Bodyweight only")
        #expect(summary([.bodyweight]) == "Bodyweight only")
        #expect(summary([.dumbbell]) == "1 piece of equipment")
        #expect(summary([.bodyweight, .bands]) == "1 piece of equipment")
        #expect(summary([.bands, .dumbbell]) == "2 pieces of equipment")
        #expect(summary(OnboardingEquipmentPreset.homeDumbbells.equipment) == "2 pieces of equipment")
    }

    @Test("Empty equipment set safely falls back to bodyweight instead of an empty workout")
    func emptyEquipmentFallsBackToBodyweight() {
        let setup = TrainingSetupPreferences()
        let exercises = setup.prescribeExercises(for: .fullBody, equipment: [])
        #expect(!exercises.isEmpty)
        #expect(exercises.allSatisfy { $0.equipmentRequired == .bodyweight })
        #expect(exercises.first?.name == "Bodyweight squat")
    }

    @Test("Bodyweight-only full body keeps Bodyweight squat first")
    func bodyweightOnlyStartsWithBodyweightSquat() {
        let setup = TrainingSetupPreferences()
        let exercises = setup.prescribeExercises(for: .fullBody, equipment: [.bodyweight])
        #expect(exercises.first?.name == "Bodyweight squat")
        #expect(exercises.allSatisfy { $0.equipmentRequired == .bodyweight })
    }

    @Test("Goal selection changes prescribed reps, rest time, and TrainingPlan goal")
    func goalAffectsPrescriptionAndPlan() {
        let strength = TrainingSetupPreferences(goal: .strength, experience: .intermediate)
        let endurance = TrainingSetupPreferences(goal: .endurance, experience: .intermediate)

        let strengthList = strength.prescribeExercises(for: .push, equipment: Set(Equipment.allCases))
        let enduranceList = endurance.prescribeExercises(for: .push, equipment: Set(Equipment.allCases))

        #expect(strength.targetReps <= 5)
        #expect(endurance.targetReps >= 12)
        #expect(strengthList.first?.reps == String(strength.targetReps))
        #expect(enduranceList.first?.reps == String(endurance.targetReps))
        #expect((strengthList.first?.restSeconds ?? 0) > (enduranceList.first?.restSeconds ?? 0))
        #expect(strength.makeTrainingPlan().goal == .strength)
        #expect(endurance.makeTrainingPlan().goal == .endurance)
    }

    @Test("Experience level scales working sets and exercise count")
    func experienceScalesVolume() {
        let beginner = TrainingSetupPreferences(experience: .beginner, workoutDurationMinutes: 45)
        let intermediate = TrainingSetupPreferences(experience: .intermediate, workoutDurationMinutes: 45)
        let advanced = TrainingSetupPreferences(experience: .advanced, workoutDurationMinutes: 45)

        let beginnerList = beginner.prescribeExercises(for: .fullBody, equipment: Set(Equipment.allCases))
        let intermediateList = intermediate.prescribeExercises(for: .fullBody, equipment: Set(Equipment.allCases))
        let advancedList = advanced.prescribeExercises(for: .fullBody, equipment: Set(Equipment.allCases))

        #expect((beginnerList.first?.sets ?? 0) < (intermediateList.first?.sets ?? 0))
        #expect((intermediateList.first?.sets ?? 0) < (advancedList.first?.sets ?? 0))
        #expect(beginnerList.count <= intermediateList.count)
        #expect(advancedList.count == intermediateList.count)
    }

    @Test("Workout duration scales exercise count from 30 min to 75 min")
    func durationScalesExerciseCount() {
        let equipment = Set(Equipment.allCases)
        let counts = WorkoutDurationOption.allCases.map { option in
            TrainingSetupPreferences(
                experience: .intermediate,
                workoutDurationMinutes: option.minutes
            ).prescribeExercises(for: .fullBody, equipment: equipment).count
        }
        #expect(counts == [4, 5, 6, 7])
    }

    @Test("Extra full-body slots are shared one per movement group", arguments: [
        (TrainingExperience.intermediate, 45),
        (TrainingExperience.beginner, 60),
    ])
    func fillIsRoundRobin(experience: TrainingExperience, minutes: Int) {
        let exercises = TrainingSetupPreferences(
            experience: experience,
            workoutDurationMinutes: minutes
        ).prescribeExercises(for: .fullBody, equipment: Set(Equipment.allCases))
        let counts = Dictionary(grouping: exercises, by: \.group).mapValues(\.count)

        #expect(counts == [.legs: 2, .push: 2, .pull: 1])
    }

    @Test("Bodyweight only never needs a bar", arguments: PlannedSessionKind.allCases, [TrainingExperience.beginner, .advanced])
    func bodyweightNeedsNoBar(kind: PlannedSessionKind, experience: TrainingExperience) {
        let barDependent: Set<String> = ["Pull-up", "Chin-up", "Hanging leg raise", "Tricep dips"]

        for minutes in WorkoutDurationOption.allCases.map(\.minutes) {
            let setup = TrainingSetupPreferences(experience: experience, workoutDurationMinutes: minutes)
            for equipment: Set<Equipment> in [[], [.bodyweight]] {
                let exercises = setup.prescribeExercises(for: kind, equipment: equipment)
                #expect(barDependent.isDisjoint(with: exercises.map(\.name)))
                #expect(exercises.count >= 3)
            }
        }
    }

    @Test("A day keeps its duration when its exercises change")
    func dayDurationResolution() {
        func resolve(_ requested: Int?, _ current: Int?, _ configured: Int?, rest: Bool = false) -> Int? {
            TrainingSetupPreferences.dayDurationMinutes(
                requested: requested, current: current, configured: configured, isRest: rest)
        }

        #expect(resolve(nil, 60, 45) == 60)
        #expect(resolve(30, 60, 45) == 30)
        #expect(resolve(nil, nil, 45) == 45)
        #expect(resolve(nil, nil, nil) == nil)
        #expect(resolve(nil, 60, 45, rest: true) == nil)
    }

    @Test("Days per week and split control weekly schedule and Day 0 training day")
    func scheduleMatchesDaysAndSplit() {
        let setup = TrainingSetupPreferences(daysPerWeek: 4, split: .upperLower)
        let weekSessions = (0..<7).compactMap { setup.sessionKind(onDayOffset: $0) }
        #expect(weekSessions.count == 4)
        #expect(weekSessions == [.upper, .lower, .upper, .lower])
        #expect(setup.sessionKind(onDayOffset: 0) == .upper)
        #expect(setup.sessionKind(onDayOffset: -1) == nil)
    }

    @Test("Codable persistence round-trips all fields and migrates legacy payloads")
    func persistenceAndLegacyMigration() throws {
        let suiteName = "OnboardingSetupTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let saved = TrainingSetupPreferences(
            goal: .strength,
            experience: .advanced,
            daysPerWeek: 5,
            split: .pushPullLegs,
            workoutDurationMinutes: 60,
            startDate: Date(timeIntervalSince1970: 1_700_000_000)
        )
        saved.save(to: defaults)

        let loaded = try #require(TrainingSetupPreferences.load(from: defaults))
        #expect(loaded == saved)

        // Legacy payload without `experience` or `workoutDurationMinutes`
        let legacyJSON = """
        {
            "goal": "hypertrophy",
            "isNewToTraining": false,
            "daysPerWeek": 4,
            "split": "Upper / lower"
        }
        """
        defaults.set(Data(legacyJSON.utf8), forKey: TrainingSetupPreferences.storageKey)
        let migrated = try #require(TrainingSetupPreferences.load(from: defaults))
        #expect(migrated.goal == .hypertrophy)
        #expect(migrated.experience == .intermediate)
        #expect(migrated.daysPerWeek == 4)
        #expect(migrated.split == .upperLower)
        #expect(migrated.workoutDurationMinutes == 45)
        #expect(migrated.startDate != nil)
    }

    @Test("Split recommendation adapts sensibly to days per week")
    func splitRecommendation() {
        #expect(TrainingSplit.recommended(forDaysPerWeek: 2) == .fullBody)
        #expect(TrainingSplit.recommended(forDaysPerWeek: 3) == .fullBody)
        #expect(TrainingSplit.recommended(forDaysPerWeek: 4) == .upperLower)
        #expect(TrainingSplit.recommended(forDaysPerWeek: 5) == .pushPullLegs)
        #expect(TrainingSplit.recommended(forDaysPerWeek: 6) == .pushPullLegs)
    }

    @Test("Equipment presets map to expected valid sets")
    func equipmentPresets() {
        #expect(OnboardingEquipmentPreset.fullGym.equipment == Set(Equipment.allCases))
        #expect(OnboardingEquipmentPreset.bodyweightOnly.equipment == [.bodyweight])
        #expect(OnboardingEquipmentPreset.homeDumbbells.equipment.contains(.dumbbell))
        #expect(OnboardingEquipmentPreset.homeDumbbells.equipment.contains(.bodyweight))
    }
}
