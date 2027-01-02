import Foundation
import Testing

@testable import BetterFit

struct SmartWorkoutGeneratorTests {
    private let generator = SmartWorkoutGenerator()

    // MARK: - Fresh-Muscle Auto Selection

    @Test
    func emptyTargetRegionsAutoPicksFreshest() {
        let recovery = BodyMapRecovery(regions: [
            .chest: .sore,
            .back: .recovered,
            .legs: .recovered,
            .arms: .fatigued
        ])
        let plan = generator.generate(
            WorkoutGenerationRequest(targetRegions: [], durationMinutes: 45),
            recovery: recovery
        )
        #expect(plan.targetRegions.count == 3)
        #expect(!plan.targetRegions.contains(.chest))
        #expect(plan.targetRegions.contains(.back))
        #expect(plan.title.hasPrefix("Fresh"))
        #expect(!plan.exercises.isEmpty)
    }

    @Test
    func freshestRegionsOrdersByReadiness() {
        let recovery = BodyMapRecovery(regions: [.legs: .sore, .chest: .recovered])
        let fresh = SmartWorkoutGenerator.freshestRegions(from: recovery, count: 2)
        #expect(fresh.first == .chest)
        #expect(!fresh.contains(.legs) || fresh.count > 5)
    }

    // MARK: - Target Region Filtering

    @Test
    func explicitRegionsAreRespected() {
        let plan = generator.generate(
            WorkoutGenerationRequest(targetRegions: [.chest], durationMinutes: 45),
            recovery: BodyMapRecovery()
        )
        #expect(plan.targetRegions == [.chest])
        #expect(plan.title == "Chest")
        for exercise in plan.exercises {
            let regions = Set(exercise.exercise.muscleGroups.map { $0.bodyMapRegion })
            #expect(regions.contains("chest"))
        }
    }

    // MARK: - Equipment Filtering

    @Test
    func equipmentIsStrictlyRespected() {
        let plan = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.chest, .back],
                durationMinutes: 45,
                availableEquipment: [.dumbbell]
            ),
            recovery: BodyMapRecovery()
        )
        #expect(!plan.exercises.isEmpty)
        #expect(plan.exercises.allSatisfy { $0.exercise.equipmentRequired == .dumbbell })
    }

    @Test
    func bodyweightFallbackWhenNoEquipmentMatches() {
        // Kettlebell-only catalogue request for chest: no kettlebell chest work
        // in the pool matching available equipment still yields bodyweight.
        let plan = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.chest],
                durationMinutes: 30,
                availableEquipment: [.kettlebell]
            ),
            recovery: BodyMapRecovery()
        )
        #expect(!plan.exercises.isEmpty)
        #expect(plan.exercises.allSatisfy {
            $0.exercise.equipmentRequired == .kettlebell || $0.exercise.equipmentRequired == .bodyweight
        })
    }

    @Test
    func bodyweightHonouredWhenAvailable() {
        let plan = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.legs],
                durationMinutes: 30,
                availableEquipment: [.bodyweight]
            ),
            recovery: BodyMapRecovery()
        )
        #expect(plan.exercises.allSatisfy { $0.exercise.equipmentRequired == .bodyweight })
    }

    // MARK: - Preferences

    @Test
    func neverRecommendIsExcludedAndRecommendMoreIsBoosted() {
        let baseline = generator.generate(
            WorkoutGenerationRequest(targetRegions: [.chest], durationMinutes: 30),
            recovery: BodyMapRecovery()
        )
        guard let firstName = baseline.exercises.first?.exercise.name else {
            Issue.record("Baseline should have exercises")
            return
        }
        let boosted = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.chest],
                durationMinutes: 30,
                preferences: ["Push-up": .recommendMore, firstName.lowercased(): .neverRecommend]
            ),
            recovery: BodyMapRecovery()
        )
        #expect(!boosted.exercises.contains { $0.exercise.name.lowercased() == firstName.lowercased() })
        if boosted.exercises.contains(where: { $0.exercise.name == "Push-up" }) {
            #expect(boosted.exercises.first?.exercise.name == "Push-up")
        }
    }

    @Test
    func preferenceStoreRoundTripsAndNormalizes() {
        let suite = "SmartWorkoutGeneratorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ExercisePreferenceStore(defaults: defaults)
        #expect(store.preference(for: "Bench Press") == .normal)
        store.setPreference(.neverRecommend, for: "  Bench Press ")
        #expect(store.preference(for: "bench press") == .neverRecommend)
        #expect(store.allPreferences() == ["bench press": .neverRecommend])
        store.setPreference(.normal, for: "Bench Press")
        #expect(store.allPreferences().isEmpty)
        store.setPreference(.recommendMore, for: "Squat")
        store.reset()
        #expect(store.allPreferences().isEmpty)
    }

    // MARK: - Duration Scaling

    @Test
    func longerDurationYieldsMoreExercisesAndSetsScale() {
        let short = generator.generate(
            WorkoutGenerationRequest(targetRegions: [.chest, .back], durationMinutes: 15),
            recovery: BodyMapRecovery()
        )
        let long = generator.generate(
            WorkoutGenerationRequest(targetRegions: [.chest, .back, .legs], durationMinutes: 90),
            recovery: BodyMapRecovery()
        )
        #expect(long.exercises.count > short.exercises.count)
        #expect(short.estimatedDurationMinutes <= 15)
        #expect(long.estimatedDurationMinutes <= 90)
        #expect(long.exercises.allSatisfy { !$0.sets.isEmpty })
    }

    @Test
    func excludeNamesYieldFreshVarietyOnRegenerate() {
        let first = generator.generate(
            WorkoutGenerationRequest(targetRegions: [.chest, .back], durationMinutes: 45),
            recovery: BodyMapRecovery()
        )
        let second = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.chest, .back],
                durationMinutes: 45,
                excludeExerciseNames: Set(first.exercises.map { $0.exercise.name })
            ),
            recovery: BodyMapRecovery()
        )
        let firstNames = Set(first.exercises.map { $0.exercise.name })
        #expect(second.exercises.allSatisfy { !firstNames.contains($0.exercise.name) })
    }

    // MARK: - Supersets / Warmup / Cooldown

    @Test
    func supersetsAreNonOverlapping() {
        let plan = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.chest, .back],
                durationMinutes: 60,
                enableSupersets: true
            ),
            recovery: BodyMapRecovery()
        )
        #expect(!plan.supersetPairs.isEmpty)
        let paired = plan.supersetPairs.flatMap { [$0.0, $0.1] }
        #expect(Set(paired).count == paired.count)
        let ids = Set(plan.exercises.map(\.id))
        #expect(paired.allSatisfy { ids.contains($0) })
    }

    @Test
    func warmupAndCooldownRespectToggles() {
        let withBoth = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.legs], durationMinutes: 30, includeWarmup: true, includeCooldown: true
            ),
            recovery: BodyMapRecovery()
        )
        #expect(!withBoth.warmupExercises.isEmpty)
        #expect(!withBoth.cooldownStretches.isEmpty)
        let without = generator.generate(
            WorkoutGenerationRequest(
                targetRegions: [.legs], durationMinutes: 30, includeWarmup: false, includeCooldown: false
            ),
            recovery: BodyMapRecovery()
        )
        #expect(without.warmupExercises.isEmpty)
        #expect(without.cooldownStretches.isEmpty)
    }

    // MARK: - Manual Recovery Override

    @Test
    func manualOverrideStoresExactPercentageAndStatus() {
        let manager = BodyMapManager()
        manager.setManualRecovery(for: .chest, percentage: 63)
        #expect(manager.readinessPercentage(for: .chest) == 63)
        #expect(manager.getRecoveryStatus(for: .chest) == .slightlyFatigued)
        #expect(manager.getRecoveryMap().regions[.chest] == .slightlyFatigued)

        manager.setManualRecovery(for: .chest, percentage: 20)
        #expect(manager.readinessPercentage(for: .chest) == 20)
        #expect(manager.getRecoveryStatus(for: .chest) == .sore)

        manager.setManualRecovery(for: .legs, percentage: 150)
        #expect(manager.readinessPercentage(for: .legs) == 100)
        manager.setManualRecovery(for: .legs, percentage: -5)
        #expect(manager.readinessPercentage(for: .legs) == 0)
    }

    @Test
    func manualOverridePersistsAcrossSnapshotsAndResetClears() {
        let manager = BodyMapManager()
        manager.setManualRecovery(for: .back, percentage: 42)
        _ = manager.getRecoveryMap()
        _ = manager.getRecoveryMap()
        #expect(manager.readinessPercentage(for: .back) == 42)
        #expect(BodyMapRecovery(regions: [.back: .fatigued]).readinessPercentage(for: .back) == 50)
        manager.reset()
        #expect(manager.readinessPercentage(for: .back) == 100)
        #expect(manager.getRecoveryStatus(for: .back) == .recovered)
    }

    @Test
    func generatorUsesManagerRecoveryForFreshMuscles() {
        let manager = BodyMapManager()
        manager.setManualRecovery(for: .chest, percentage: 10)
        let plan = generator.generate(
            WorkoutGenerationRequest(targetRegions: [], durationMinutes: 45),
            bodyMapManager: manager
        )
        #expect(!plan.targetRegions.contains(.chest))
    }
}
