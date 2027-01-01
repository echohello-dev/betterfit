import Foundation

/// Represents a workout session
public struct Workout: Identifiable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var exercises: [WorkoutExercise]
    public var date: Date
    public var duration: TimeInterval?
    public var isCompleted: Bool
    public var templateId: UUID?
    /// Indicates whether the session was started as a set-tracked workout (e.g. an empty
    /// Quick workout before any exercises are added). `nil` for legacy or non-set records.
    public var tracksSets: Bool?

    public init(
        id: UUID = UUID(),
        name: String,
        exercises: [WorkoutExercise] = [],
        date: Date = Date(),
        duration: TimeInterval? = nil,
        isCompleted: Bool = false,
        templateId: UUID? = nil,
        tracksSets: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.exercises = exercises
        self.date = date
        self.duration = duration
        self.isCompleted = isCompleted
        self.templateId = templateId
        self.tracksSets = tracksSets
    }
}

/// How hard an exercise felt, rated on a four-step scale.
public enum ExertionRating: Int, CaseIterable, Codable, Equatable, Sendable {
    case easy = 1
    case ideal = 2
    case hard = 3
    case maxEffort = 4

    public var displayName: String {
        switch self {
        case .easy: return "Easy"
        case .ideal: return "Ideal"
        case .hard: return "Hard"
        case .maxEffort: return "Max effort"
        }
    }

    public var detail: String {
        switch self {
        case .easy: return "Could do 4+ more reps"
        case .ideal: return "Challenging, 2–3 reps left"
        case .hard: return "1 rep left in reserve"
        case .maxEffort: return "0 reps left / failure"
        }
    }

    public var title: String { displayName }

    public var subtitle: String { detail }
}

/// Represents an exercise within a workout with its sets
public struct WorkoutExercise: Identifiable, Codable, Equatable {
    public let id: UUID
    public var exercise: Exercise
    public var sets: [ExerciseSet]
    public var notes: String?
    public var exertionRating: ExertionRating?

    public init(
        id: UUID = UUID(),
        exercise: Exercise,
        sets: [ExerciseSet] = [],
        notes: String? = nil,
        exertionRating: ExertionRating? = nil
    ) {
        self.id = id
        self.exercise = exercise
        self.sets = sets
        self.notes = notes
        self.exertionRating = exertionRating
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id
        case exercise
        case sets
        case notes
        case exertionRating
    }

    /// Decodes legacy payloads that predate `exertionRating` by defaulting to `nil`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.exercise = try container.decode(Exercise.self, forKey: .exercise)
        self.sets = try container.decode([ExerciseSet].self, forKey: .sets)
        self.notes = try container.decodeIfPresent(String.self, forKey: .notes)
        self.exertionRating = try container.decodeIfPresent(ExertionRating.self, forKey: .exertionRating)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(exercise, forKey: .exercise)
        try container.encode(sets, forKey: .sets)
        try container.encodeIfPresent(notes, forKey: .notes)
        try container.encodeIfPresent(exertionRating, forKey: .exertionRating)
    }
}
