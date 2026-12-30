import BetterFit
import Foundation

/// App-layer adapter around `TrainingSetupPreferences` for `WorkoutPlanManager` and onboarding views.
struct TrainingSetup: Codable, Equatable {
    static let storageKey = TrainingSetupPreferences.storageKey

    typealias Split = TrainingSplit

    var preferences: TrainingSetupPreferences

    var goal: TrainingGoal {
        get { preferences.goal }
        set { preferences.goal = newValue }
    }

    var experience: TrainingExperience {
        get { preferences.experience }
        set { preferences.experience = newValue }
    }

    var isNewToTraining: Bool {
        get { preferences.isNewToTraining }
        set { preferences.isNewToTraining = newValue }
    }

    var daysPerWeek: Int {
        get { preferences.daysPerWeek }
        set { preferences.daysPerWeek = TrainingSetupPreferences.clampedDays(newValue) }
    }

    var split: TrainingSplit {
        get { preferences.split }
        set { preferences.split = newValue }
    }

    var workoutDurationMinutes: Int {
        get { preferences.workoutDurationMinutes }
        set { preferences.workoutDurationMinutes = TrainingSetupPreferences.clampedDuration(newValue) }
    }

    var durationOption: WorkoutDurationOption {
        get { preferences.durationOption }
        set { preferences.durationOption = newValue }
    }

    var startDate: Date? {
        get { preferences.startDate }
        set { preferences.startDate = newValue }
    }

    var firstWorkoutType: WorkoutType {
        WorkoutType(sessionKind: preferences.firstSessionKind)
    }

    init(
        goal: TrainingGoal = .generalFitness,
        experience: TrainingExperience = .beginner,
        daysPerWeek: Int = TrainingSetupPreferences.defaultDaysPerWeek,
        split: TrainingSplit = .fullBody,
        workoutDurationMinutes: Int = TrainingSetupPreferences.defaultDurationMinutes,
        startDate: Date? = nil
    ) {
        self.preferences = TrainingSetupPreferences(
            goal: goal,
            experience: experience,
            daysPerWeek: daysPerWeek,
            split: split,
            workoutDurationMinutes: workoutDurationMinutes,
            startDate: startDate
        )
    }

    init(preferences: TrainingSetupPreferences) {
        self.preferences = preferences
    }

    // MARK: - Codable (transparently encodes/decodes the shared preferences JSON format)

    init(from decoder: Decoder) throws {
        self.preferences = try TrainingSetupPreferences(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        try preferences.encode(to: encoder)
    }

    // MARK: - Persistence

    static func load(
        from defaults: UserDefaults = .standard,
        scope: TrainingSetupScope = .guest
    ) -> TrainingSetup? {
        TrainingSetupPreferences.load(from: defaults, scope: scope).map(TrainingSetup.init(preferences:))
    }

    func save(
        to defaults: UserDefaults = .standard,
        scope: TrainingSetupScope = .guest
    ) {
        preferences.save(to: defaults, scope: scope)
    }

    // MARK: - Plan Generation

    func makeTrainingPlan(createdDate: Date = .now) -> TrainingPlan {
        preferences.makeTrainingPlan(createdDate: createdDate)
    }

    func workoutType(onDayOffset offset: Int) -> WorkoutType? {
        preferences.sessionKind(onDayOffset: offset).map(WorkoutType.init(sessionKind:))
    }

    func exercises(for type: WorkoutType, equipment: Set<Equipment>) -> [PlannedExercise] {
        guard let kind = type.plannedSessionKind else { return [] }
        return preferences.prescribeExercises(for: kind, equipment: equipment).map { item in
            PlannedExercise(
                name: item.name,
                category: item.group.exerciseCategory,
                sets: item.sets,
                reps: item.reps,
                muscleGroups: item.muscleGroups,
                equipmentRequired: item.equipmentRequired
            )
        }
    }
}

// MARK: - Type Bridges

extension WorkoutType {
    init(sessionKind: PlannedSessionKind) {
        switch sessionKind {
        case .push: self = .push
        case .pull: self = .pull
        case .legs: self = .legs
        case .upper: self = .upper
        case .lower: self = .lower
        case .fullBody: self = .fullBody
        }
    }

    var plannedSessionKind: PlannedSessionKind? {
        switch self {
        case .push: return .push
        case .pull: return .pull
        case .legs: return .legs
        case .upper: return .upper
        case .lower: return .lower
        case .fullBody: return .fullBody
        case .cardio, .rest: return nil
        }
    }
}

private extension OnboardingMovementGroup {
    var exerciseCategory: ExerciseCategory {
        switch self {
        case .legs: return .legs
        case .push: return .push
        case .pull: return .pull
        case .core: return .core
        }
    }
}
