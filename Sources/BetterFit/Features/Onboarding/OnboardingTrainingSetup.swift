import Foundation

// MARK: - Training Setup Scope

/// Storage scope isolating guest onboarding preferences from signed-in accounts.
public enum TrainingSetupScope: Equatable, Hashable, Sendable {
    case guest
    case account(UUID)

    /// An unscoped legacy setup has no reliable owner. Ask each account without its own setup.
    public func needsAccountSetup(in defaults: UserDefaults) -> Bool {
        guard case .account = self else { return false }
        return TrainingSetupPreferences.load(from: defaults, scope: self) == nil
    }

    public var storageKey: String {
        switch self {
        case .guest:
            return TrainingSetupPreferences.storageKey
        case .account(let id):
            return "\(TrainingSetupPreferences.storageKey).account.\(id.uuidString)"
        }
    }
}

// MARK: - Training Setup Preferences

/// Persisted onboarding training preferences and deterministic plan generator.
public struct TrainingSetupPreferences: Codable, Equatable, Sendable {
    public static let storageKey = "betterfit.trainingSetup"
    public static let defaultDaysPerWeek = 3
    public static let defaultDurationMinutes = WorkoutDurationOption.standard.minutes

    public var goal: TrainingGoal
    public var experience: TrainingExperience
    public var daysPerWeek: Int
    public var split: TrainingSplit
    public var workoutDurationMinutes: Int
    public var startDate: Date?
    /// Identifies the training plan built from this setup, so relaunches restore it.
    public var planID: UUID?

    public var isNewToTraining: Bool {
        get { experience.isNewToTraining }
        set { experience = TrainingExperience(isNewToTraining: newValue) }
    }

    public var durationOption: WorkoutDurationOption {
        get { WorkoutDurationOption.nearest(to: workoutDurationMinutes) }
        set { workoutDurationMinutes = newValue.minutes }
    }

    public init(
        goal: TrainingGoal = .generalFitness,
        experience: TrainingExperience = .beginner,
        daysPerWeek: Int = defaultDaysPerWeek,
        split: TrainingSplit = .fullBody,
        workoutDurationMinutes: Int = defaultDurationMinutes,
        startDate: Date? = nil
    ) {
        self.goal = goal
        self.experience = experience
        self.daysPerWeek = Self.clampedDays(daysPerWeek)
        self.split = split
        self.workoutDurationMinutes = Self.clampedDuration(workoutDurationMinutes)
        self.startDate = startDate
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case goal
        case experience
        case isNewToTraining
        case daysPerWeek
        case split
        case workoutDurationMinutes
        case startDate
        case planID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.goal = try container.decodeIfPresent(TrainingGoal.self, forKey: .goal) ?? .generalFitness
        if let decodedExperience = try container.decodeIfPresent(
            TrainingExperience.self,
            forKey: .experience
        ) {
            self.experience = decodedExperience
        } else {
            let legacyNew = try container.decodeIfPresent(Bool.self, forKey: .isNewToTraining) ?? true
            self.experience = TrainingExperience(isNewToTraining: legacyNew)
        }
        let rawDays = try container.decodeIfPresent(Int.self, forKey: .daysPerWeek)
            ?? Self.defaultDaysPerWeek
        self.daysPerWeek = Self.clampedDays(rawDays)
        self.split = try container.decodeIfPresent(TrainingSplit.self, forKey: .split) ?? .fullBody
        let rawDuration = try container.decodeIfPresent(Int.self, forKey: .workoutDurationMinutes)
            ?? Self.defaultDurationMinutes
        self.workoutDurationMinutes = Self.clampedDuration(rawDuration)
        self.startDate = try container.decodeIfPresent(Date.self, forKey: .startDate)
        self.planID = try container.decodeIfPresent(UUID.self, forKey: .planID)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(goal, forKey: .goal)
        try container.encode(experience, forKey: .experience)
        try container.encode(isNewToTraining, forKey: .isNewToTraining)
        try container.encode(Self.clampedDays(daysPerWeek), forKey: .daysPerWeek)
        try container.encode(split, forKey: .split)
        try container.encode(Self.clampedDuration(workoutDurationMinutes), forKey: .workoutDurationMinutes)
        try container.encodeIfPresent(startDate, forKey: .startDate)
        try container.encodeIfPresent(planID, forKey: .planID)
    }

    // MARK: - Persistence

    public static func load(
        from defaults: UserDefaults = .standard,
        scope: TrainingSetupScope = .guest
    ) -> TrainingSetupPreferences? {
        guard let data = defaults.data(forKey: scope.storageKey),
              var setup = try? JSONDecoder().decode(Self.self, from: data) else {
            return nil
        }
        if setup.startDate == nil {
            setup.startDate = .now
            setup.save(to: defaults, scope: scope)
        }
        return setup
    }

    public func save(
        to defaults: UserDefaults = .standard,
        scope: TrainingSetupScope = .guest
    ) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: scope.storageKey)
    }

    // MARK: - Validation & Schedule

    /// Target minutes for a plan day after an edit. `requested` is an explicit change (such as
    /// trimming); otherwise the day keeps its own duration, whatever its exercise count.
    public static func dayDurationMinutes(
        requested: Int?,
        current: Int?,
        configured: Int?,
        isRest: Bool
    ) -> Int? {
        isRest ? nil : requested ?? current ?? configured
    }

    public static func clampedDays(_ days: Int) -> Int {
        min(max(days, 1), 7)
    }

    public static func clampedDuration(_ minutes: Int) -> Int {
        min(max(minutes, 20), 120)
    }

    /// Ensures equipment is never empty so onboarding always builds a usable first session.
    public static func sanitizedEquipment(_ equipment: Set<Equipment>) -> Set<Equipment> {
        equipment.isEmpty ? [.bodyweight] : equipment
    }

    /// Plan Review counts physical gear. Empty selections use the bodyweight fallback.
    public static func equipmentSummary(_ equipment: Set<Equipment>) -> String {
        switch equipment.subtracting([.bodyweight]).count {
        case 0: return OnboardingEquipmentPreset.bodyweightOnly.title
        case 1: return "1 piece of equipment"
        case let count: return "\(count) pieces of equipment"
        }
    }

    /// Returns the scheduled session focus for `offset` days after `startDate` (`nil` = rest day).
    public func sessionKind(onDayOffset offset: Int) -> PlannedSessionKind? {
        guard offset >= 0 else { return nil }
        let days = Self.clampedDays(daysPerWeek)
        let daysOfWeek = (0..<days).map { $0 * 7 / days }
        guard let withinWeek = daysOfWeek.firstIndex(of: offset % 7) else { return nil }
        let session = offset / 7 * days + withinWeek
        let kinds = split.sessionKinds
        return kinds[session % kinds.count]
    }

    /// First workout session focus (Day 0 is always a training day).
    public var firstSessionKind: PlannedSessionKind {
        sessionKind(onDayOffset: 0) ?? split.sessionKinds.first ?? .fullBody
    }

    func sessions(weekIndex: Int) -> [PlannedSessionKind] {
        (0..<7).compactMap { sessionKind(onDayOffset: weekIndex * 7 + $0) }
    }

    /// Builds a real `TrainingPlan` for `BetterFit.planManager`.
    public func makeTrainingPlan(createdDate: Date = .now) -> TrainingPlan {
        let clamped = Self.clampedDays(daysPerWeek)
        let summary = "\(clamped) days · \(workoutDurationMinutes) min · \(experience.title)"
        let ids = Dictionary(uniqueKeysWithValues: split.sessionKinds.map { ($0, UUID()) })
        let weeks = (0..<4).map { index in
            let workouts = sessions(weekIndex: index).compactMap { ids[$0] }
            return TrainingWeek(weekNumber: index + 1, workouts: workouts, notes: summary)
        }
        return TrainingPlan(
            id: planID ?? UUID(),
            name: "\(split.rawValue) · \(goal.onboardingTitle)",
            description: "\(experience.title) · \(clamped) days/week · \(workoutDurationMinutes) min",
            weeks: weeks,
            currentWeek: 0,
            goal: goal,
            createdDate: createdDate,
            aiAdapted: false
        )
    }

    /// Target reps for this goal and experience level.
    public var targetReps: Int {
        let range = goal.repRange
        switch experience {
        case .beginner:
            return range.upperBound
        case .intermediate:
            return (range.lowerBound + range.upperBound) / 2
        case .advanced:
            return max(range.lowerBound, (range.lowerBound + range.upperBound) / 2 - 1)
        }
    }
}
