import Foundation

/// The role a set plays within an exercise.
public enum SetType: String, CaseIterable, Codable, Equatable, Sendable {
    case warmup
    case normal
    case dropSet
    case failure

    /// Compact badge shown in set rows.
    public var badgeLabel: String {
        switch self {
        case .warmup: return "W"
        case .normal: return "•"
        case .dropSet: return "D"
        case .failure: return "F"
        }
    }

    public var displayName: String {
        switch self {
        case .warmup: return "Warm-up"
        case .normal: return "Working"
        case .dropSet: return "Drop set"
        case .failure: return "Failure"
        }
    }
}

/// Represents a single set in an exercise
public struct ExerciseSet: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var reps: Int
    public var weight: Double?
    public var isCompleted: Bool
    public var timestamp: Date?
    public var autoTracked: Bool
    public var setType: SetType

    public init(
        id: UUID = UUID(),
        reps: Int,
        weight: Double? = nil,
        isCompleted: Bool = false,
        timestamp: Date? = nil,
        autoTracked: Bool = false,
        setType: SetType = .normal
    ) {
        self.id = id
        self.reps = reps
        self.weight = weight
        self.isCompleted = isCompleted
        self.timestamp = timestamp
        self.autoTracked = autoTracked
        self.setType = setType
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id
        case reps
        case weight
        case isCompleted
        case timestamp
        case autoTracked
        case setType
    }

    /// Decodes legacy payloads that predate `setType` by defaulting to `.normal`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.reps = try container.decode(Int.self, forKey: .reps)
        self.weight = try container.decodeIfPresent(Double.self, forKey: .weight)
        self.isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        self.timestamp = try container.decodeIfPresent(Date.self, forKey: .timestamp)
        self.autoTracked = try container.decodeIfPresent(Bool.self, forKey: .autoTracked) ?? false
        self.setType = try container.decodeIfPresent(SetType.self, forKey: .setType) ?? .normal
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(reps, forKey: .reps)
        try container.encodeIfPresent(weight, forKey: .weight)
        try container.encode(isCompleted, forKey: .isCompleted)
        try container.encodeIfPresent(timestamp, forKey: .timestamp)
        try container.encode(autoTracked, forKey: .autoTracked)
        try container.encode(setType, forKey: .setType)
    }
}
