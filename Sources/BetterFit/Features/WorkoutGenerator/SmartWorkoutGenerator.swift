import Foundation

// MARK: - Fitness Goal

/// The codebase's goal type is `TrainingGoal`; `FitnessGoal` is the name used
/// by onboarding-facing call sites for the same concept.
public typealias FitnessGoal = TrainingGoal

// MARK: - Workout Generation Request

public struct WorkoutGenerationRequest: Equatable, Sendable {
    public var targetRegions: Set<BodyRegion>
    public var durationMinutes: Int
    public var goal: FitnessGoal
    public var experience: TrainingExperience
    public var availableEquipment: Set<Equipment>
    public var includeWarmup: Bool
    public var includeCooldown: Bool
    public var enableSupersets: Bool
    public var preferences: [String: ExerciseRecommendationPreference]
    public var excludeExerciseNames: Set<String>

    public init(
        targetRegions: Set<BodyRegion> = [],
        durationMinutes: Int = 45,
        goal: FitnessGoal = .hypertrophy,
        experience: TrainingExperience = .intermediate,
        availableEquipment: Set<Equipment> = Set(Equipment.allCases),
        includeWarmup: Bool = true,
        includeCooldown: Bool = true,
        enableSupersets: Bool = false,
        preferences: [String: ExerciseRecommendationPreference] = [:],
        excludeExerciseNames: Set<String> = []
    ) {
        self.targetRegions = targetRegions
        self.durationMinutes = durationMinutes
        self.goal = goal
        self.experience = experience
        self.availableEquipment = availableEquipment
        self.includeWarmup = includeWarmup
        self.includeCooldown = includeCooldown
        self.enableSupersets = enableSupersets
        self.preferences = preferences
        self.excludeExerciseNames = excludeExerciseNames
    }
}

// MARK: - Generated Workout Plan

public struct GeneratedWorkoutPlan: Equatable {
    public var title: String
    public var targetRegions: [BodyRegion]
    public var exercises: [WorkoutExercise]
    public var warmupExercises: [String]
    public var cooldownStretches: [String]
    public var supersetPairs: [(UUID, UUID)]
    public var estimatedDurationMinutes: Int

    public init(
        title: String,
        targetRegions: [BodyRegion],
        exercises: [WorkoutExercise],
        warmupExercises: [String] = [],
        cooldownStretches: [String] = [],
        supersetPairs: [(UUID, UUID)] = [],
        estimatedDurationMinutes: Int
    ) {
        self.title = title
        self.targetRegions = targetRegions
        self.exercises = exercises
        self.warmupExercises = warmupExercises
        self.cooldownStretches = cooldownStretches
        self.supersetPairs = supersetPairs
        self.estimatedDurationMinutes = estimatedDurationMinutes
    }

    public static func == (lhs: GeneratedWorkoutPlan, rhs: GeneratedWorkoutPlan) -> Bool {
        lhs.title == rhs.title
            && lhs.targetRegions == rhs.targetRegions
            && lhs.exercises == rhs.exercises
            && lhs.warmupExercises == rhs.warmupExercises
            && lhs.cooldownStretches == rhs.cooldownStretches
            && lhs.estimatedDurationMinutes == rhs.estimatedDurationMinutes
            && lhs.supersetPairs.count == rhs.supersetPairs.count
            && zip(lhs.supersetPairs, rhs.supersetPairs).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
    }
}

// MARK: - Smart Workout Generator

/// Builds a workout from the built-in exercise catalogue, honouring target
/// regions (or the freshest recovered regions), equipment, and preferences.
public struct SmartWorkoutGenerator {
    public let catalogue: [Exercise]

    public init(catalogue: [Exercise] = SmartWorkoutGenerator.defaultCatalogue) {
        self.catalogue = catalogue
    }

    public static var defaultCatalogue: [Exercise] {
        ExerciseTemplate.allTemplates.map { template in
            Exercise(
                name: template.name,
                equipmentRequired: template.equipmentRequired,
                muscleGroups: template.muscleGroups
            )
        }
    }

    // MARK: - Generate

    public func generate(
        _ request: WorkoutGenerationRequest,
        recovery: BodyMapRecovery = BodyMapRecovery()
    ) -> GeneratedWorkoutPlan {
        let regions = resolvedRegions(for: request, recovery: recovery)
        let targetCount = exerciseCount(for: request)
        let picked = pickExercises(for: request, regions: regions, count: targetCount)
        let workoutExercises = picked.enumerated().map { index, exercise in
            makeWorkoutExercise(exercise, isPrimary: index < 2, request: request)
        }
        let pairs = request.enableSupersets ? supersetPairs(for: workoutExercises) : []
        return GeneratedWorkoutPlan(
            title: title(for: regions, autoSelected: request.targetRegions.isEmpty),
            targetRegions: regions,
            exercises: workoutExercises,
            warmupExercises: request.includeWarmup ? warmup(for: regions) : [],
            cooldownStretches: request.includeCooldown ? cooldown(for: regions) : [],
            supersetPairs: pairs,
            estimatedDurationMinutes: estimatedDuration(for: workoutExercises, request: request)
        )
    }

    public func generate(
        _ request: WorkoutGenerationRequest,
        bodyMapManager: BodyMapManager
    ) -> GeneratedWorkoutPlan {
        generate(request, recovery: bodyMapManager.getRecoveryMap())
    }

    /// Freshest regions first, based on exact readiness when a manager is the
    /// source, otherwise the status stored in the recovery snapshot.
    public static func freshestRegions(from recovery: BodyMapRecovery, count: Int = 3) -> [BodyRegion] {
        let canonical = BodyRegion.allCases.filter { $0 != .other }
        return canonical
            .sorted { lhs, rhs in
                let left = readiness(of: lhs, in: recovery)
                let right = readiness(of: rhs, in: recovery)
                if left != right { return left > right }
                return (canonical.firstIndex(of: lhs) ?? 0) < (canonical.firstIndex(of: rhs) ?? 0)
            }
            .prefix(max(1, count))
            .map { $0 }
    }

    static func readiness(of region: BodyRegion, in recovery: BodyMapRecovery) -> Double {
        recovery.readinessPercentage(for: region)
    }

    // MARK: - Region Resolution

    private func resolvedRegions(for request: WorkoutGenerationRequest, recovery: BodyMapRecovery) -> [BodyRegion] {
        let requested = BodyRegion.allCases.filter { request.targetRegions.contains($0) && $0 != .other }
        guard requested.isEmpty else { return requested }
        let count = request.durationMinutes >= 45 ? 3 : 2
        return Self.freshestRegions(from: recovery, count: count)
    }

    // MARK: - Exercise Selection

    private func exerciseCount(for request: WorkoutGenerationRequest) -> Int {
        let base: Int
        switch request.durationMinutes {
        case ..<22: base = 3
        case ..<37: base = 4
        case ..<52: base = 5
        case ..<67: base = 6
        case ..<82: base = 7
        default: base = 8
        }
        if request.experience == .beginner { return max(3, base - 1) }
        return base
    }

    private func pickExercises(
        for request: WorkoutGenerationRequest,
        regions: [BodyRegion],
        count: Int
    ) -> [Exercise] {
        let excluded = Set(request.excludeExerciseNames.map { $0.lowercased() })
        let preferences = Dictionary(
            request.preferences.map { (key: $0.key.lowercased(), value: $0.value) },
            uniquingKeysWith: { _, last in last }
        )
        func preference(for exercise: Exercise) -> ExerciseRecommendationPreference {
            preferences[exercise.name.lowercased()] ?? .normal
        }
        func score(for exercise: Exercise) -> Int {
            switch preference(for: exercise) {
            case .recommendMore: return 100
            case .normal: return 0
            case .recommendLess: return -100
            case .neverRecommend: return Int.min
            }
        }

        let eligible = catalogue.filter { exercise in
            !excluded.contains(exercise.name.lowercased())
                && preference(for: exercise) != .neverRecommend
                && !exerciseRegions(for: exercise).isDisjoint(with: regions)
        }
        // Strict equipment rule, with a bodyweight fallback only when nothing matches.
        var pool = eligible.filter { request.availableEquipment.contains($0.equipmentRequired) }
        if pool.isEmpty {
            pool = eligible.filter { $0.equipmentRequired == .bodyweight }
        }

        // Round-robin across regions so every target gets work before repeats.
        var picked: [Exercise] = []
        var used = Set<String>()
        var queues: [[Exercise]] = regions.map { region in
            pool.filter { exerciseRegions(for: $0).contains(region) }
                .enumerated()
                .sorted { lhs, rhs in
                    let leftScore = score(for: lhs.element)
                    let rightScore = score(for: rhs.element)
                    if leftScore != rightScore { return leftScore > rightScore }
                    return lhs.offset < rhs.offset
                }
                .map(\.element)
        }
        var progressed = true
        while picked.count < count, progressed {
            progressed = false
            for index in queues.indices where picked.count < count {
                while let next = queues[index].first, used.contains(next.name.lowercased()) {
                    queues[index].removeFirst()
                }
                guard let next = queues[index].first else { continue }
                queues[index].removeFirst()
                used.insert(next.name.lowercased())
                picked.append(next)
                progressed = true
            }
        }
        return picked
    }

    private func exerciseRegions(for exercise: Exercise) -> Set<BodyRegion> {
        Set(exercise.muscleGroups.map { BodyRegion(rawValue: $0.bodyMapRegion) ?? .other })
    }

    // MARK: - Prescription

    private func makeWorkoutExercise(
        _ exercise: Exercise,
        isPrimary: Bool,
        request: WorkoutGenerationRequest
    ) -> WorkoutExercise {
        let sets = request.experience.setsPerExercise(
            forDurationMinutes: request.durationMinutes,
            isPrimary: isPrimary
        )
        let reps: Int
        switch request.goal {
        case .strength, .powerlifting: reps = 5
        case .hypertrophy: reps = 10
        case .endurance: reps = 15
        case .generalFitness: reps = 12
        case .weightLoss: reps = 12
        }
        return WorkoutExercise(
            exercise: exercise,
            sets: (0..<max(1, sets)).map { _ in ExerciseSet(reps: reps) }
        )
    }

    private func estimatedDuration(for exercises: [WorkoutExercise], request: WorkoutGenerationRequest) -> Int {
        let totalSets = exercises.reduce(0) { $0 + $1.sets.count }
        var estimate = totalSets * 3 + exercises.count * 2
        if request.includeWarmup { estimate += 5 }
        if request.includeCooldown { estimate += 5 }
        return max(10, min(request.durationMinutes, estimate))
    }

    // MARK: - Supersets

    private func supersetPairs(for exercises: [WorkoutExercise]) -> [(UUID, UUID)] {
        var pairs: [(UUID, UUID)] = []
        var used = Set<UUID>()
        for exercise in exercises where !used.contains(exercise.id) {
            guard let partner = exercises.first(where: { candidate in
                !used.contains(candidate.id) && candidate.id != exercise.id
                    && exerciseRegions(for: candidate.exercise).isDisjoint(with: exerciseRegions(for: exercise.exercise))
            }) else { continue }
            pairs.append((exercise.id, partner.id))
            used.insert(exercise.id)
            used.insert(partner.id)
        }
        return pairs
    }

    // MARK: - Warmup / Cooldown / Title

    private func warmup(for regions: [BodyRegion]) -> [String] {
        var cues = ["March in place — 60 seconds", "Arm circles — 30 seconds"]
        for region in regions {
            switch region {
            case .legs: cues.append("Bodyweight squats — 8 slow reps")
            case .chest, .shoulders: cues.append("Band pull-aparts — 10 reps")
            case .back: cues.append("Cat-cow — 6 reps")
            case .arms: cues.append("Wrist and elbow circles — 30 seconds")
            case .core: cues.append("Dead bug — 6 slow reps")
            case .other: break
            }
        }
        return cues
    }

    private func cooldown(for regions: [BodyRegion]) -> [String] {
        var cues = ["Slow breathing — 60 seconds"]
        for region in regions {
            switch region {
            case .legs: cues.append("Standing quad stretch — 30 seconds each side")
            case .chest: cues.append("Doorway chest stretch — 30 seconds")
            case .back: cues.append("Child's pose — 45 seconds")
            case .shoulders, .arms: cues.append("Cross-body shoulder stretch — 30 seconds each side")
            case .core: cues.append("Cobra stretch — 30 seconds")
            case .other: break
            }
        }
        return cues
    }

    private func title(for regions: [BodyRegion], autoSelected: Bool) -> String {
        let names = regions.map { regionName($0) }
        let joined: String
        switch names.count {
        case 0: joined = "Full Body"
        case 1: joined = names[0]
        case 2: joined = "\(names[0]) & \(names[1])"
        default: joined = names.dropLast().joined(separator: ", ") + " & \(names.last ?? "")"
        }
        if autoSelected {
            let hasLegs = regions.contains(.legs)
            let hasUpper = regions.contains { $0 != .legs && $0 != .core }
            if regions.count >= 3, hasLegs, hasUpper { return "Fresh Full Body" }
            return "Fresh \(joined)"
        }
        return joined
    }

    private func regionName(_ region: BodyRegion) -> String {
        switch region {
        case .chest: return "Chest"
        case .back: return "Back"
        case .shoulders: return "Shoulders"
        case .arms: return "Arms"
        case .core: return "Core"
        case .legs: return "Legs"
        case .other: return "Full Body"
        }
    }
}
