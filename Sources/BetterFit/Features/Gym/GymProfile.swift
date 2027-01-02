import Foundation

/// A named training location and the equipment available there.
///
/// A profile is the source of truth for which exercises can be recommended.
/// `EquipmentSwapManager` is fed from the active profile.
public struct GymProfile: Identifiable, Codable, Equatable {
    /// Default Olympic bar weight in kilograms (~45 lb).
    public static let defaultBarWeightKg: Double = 20.0
    /// Default heaviest dumbbell in kilograms (~100 lb).
    public static let defaultMaxDumbbellKg: Double = 45.0
    /// Default weight jump between sets in kilograms (~5 lb).
    public static let defaultWeightIncrementKg: Double = 2.5

    public let id: UUID
    public var name: String
    public var equipment: Set<Equipment>
    public var barWeightKg: Double
    public var maxDumbbellKg: Double
    public var weightIncrementKg: Double

    public init(
        id: UUID = UUID(),
        name: String,
        equipment: Set<Equipment> = Set(Equipment.allCases),
        barWeightKg: Double = GymProfile.defaultBarWeightKg,
        maxDumbbellKg: Double = GymProfile.defaultMaxDumbbellKg,
        weightIncrementKg: Double = GymProfile.defaultWeightIncrementKg
    ) {
        self.id = id
        self.name = name
        self.equipment = equipment
        self.barWeightKg = barWeightKg
        self.maxDumbbellKg = maxDumbbellKg
        self.weightIncrementKg = weightIncrementKg
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case equipment
        case barWeightKg
        case maxDumbbellKg
        case weightIncrementKg
    }

    /// Decodes legacy payloads that predate the weight settings by filling in
    /// each missing field with its default.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.equipment = try container.decode(Set<Equipment>.self, forKey: .equipment)
        self.barWeightKg = try container.decodeIfPresent(Double.self, forKey: .barWeightKg)
            ?? Self.defaultBarWeightKg
        self.maxDumbbellKg = try container.decodeIfPresent(Double.self, forKey: .maxDumbbellKg)
            ?? Self.defaultMaxDumbbellKg
        self.weightIncrementKg = try container.decodeIfPresent(Double.self, forKey: .weightIncrementKg)
            ?? Self.defaultWeightIncrementKg
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(equipment, forKey: .equipment)
        try container.encode(barWeightKg, forKey: .barWeightKg)
        try container.encode(maxDumbbellKg, forKey: .maxDumbbellKg)
        try container.encode(weightIncrementKg, forKey: .weightIncrementKg)
    }
}

// MARK: - Gym Presets

/// Fitbod-style starting points for common training locations.
public enum GymPreset: String, CaseIterable, Identifiable, Sendable {
    case commercialGym
    case homeGym
    case garageBarbell
    case hotelTravel
    case bodyweightOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .commercialGym: return "Commercial Gym"
        case .homeGym: return "Home Gym"
        case .garageBarbell: return "Garage Barbell"
        case .hotelTravel: return "Hotel / Travel"
        case .bodyweightOnly: return "Bodyweight Only"
        }
    }

    public var subtitle: String {
        switch self {
        case .commercialGym: return "Full equipment set"
        case .homeGym: return "Dumbbells, bands, bodyweight, other"
        case .garageBarbell: return "Barbell, dumbbell, kettlebell, bodyweight"
        case .hotelTravel: return "Dumbbell, bands, bodyweight"
        case .bodyweightOnly: return "Bodyweight only"
        }
    }

    public var iconName: String {
        switch self {
        case .commercialGym: return "building.2.fill"
        case .homeGym: return "house.fill"
        case .garageBarbell: return "figure.strengthtraining.traditional"
        case .hotelTravel: return "airplane"
        case .bodyweightOnly: return "figure.stand"
        }
    }

    public var defaultEquipment: Set<Equipment> {
        switch self {
        case .commercialGym: return Set(Equipment.allCases)
        case .homeGym: return [.dumbbell, .bands, .bodyweight, .other]
        case .garageBarbell: return [.barbell, .dumbbell, .kettlebell, .bodyweight]
        case .hotelTravel: return [.dumbbell, .bands, .bodyweight]
        case .bodyweightOnly: return [.bodyweight]
        }
    }

    public var defaultBarWeightKg: Double {
        switch self {
        case .commercialGym, .homeGym, .garageBarbell, .hotelTravel, .bodyweightOnly:
            return GymProfile.defaultBarWeightKg
        }
    }

    public var defaultMaxDumbbellKg: Double {
        switch self {
        case .commercialGym: return 45.0
        case .homeGym: return 30.0
        case .garageBarbell: return 45.0
        case .hotelTravel: return 25.0
        case .bodyweightOnly: return 0.0
        }
    }

    /// Builds a fresh profile for this preset, including its default weights.
    public func makeProfile() -> GymProfile {
        GymProfile(
            name: displayName,
            equipment: defaultEquipment,
            barWeightKg: defaultBarWeightKg,
            maxDumbbellKg: defaultMaxDumbbellKg,
            weightIncrementKg: GymProfile.defaultWeightIncrementKg
        )
    }
}

/// Every saved location plus the one currently in use.
///
/// Invariants held by every operation: at least one profile exists, and
/// `activeID` always names one of the stored profiles.
public struct GymProfileSet: Codable, Equatable {
    /// Name given to the profile created when none is stored.
    public static let defaultProfileName = "My gym"

    public private(set) var profiles: [GymProfile]
    public private(set) var activeID: UUID

    /// Creates a set, falling back to a single default profile when `profiles`
    /// is empty and to the first profile when `activeID` names nothing stored.
    public init(profiles: [GymProfile] = [], activeID: UUID? = nil) {
        let resolved = profiles.isEmpty
            ? [GymProfile(name: Self.defaultProfileName)]
            : profiles
        self.profiles = resolved
        self.activeID = activeID.flatMap { candidate in
            resolved.contains(where: { $0.id == candidate }) ? candidate : nil
        } ?? resolved[0].id
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case profiles
        case activeID
    }

    /// Decodes through the validating initializer so stored data can never
    /// produce an empty set or an `activeID` that names nothing.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            profiles: try container.decode([GymProfile].self, forKey: .profiles),
            activeID: try container.decodeIfPresent(UUID.self, forKey: .activeID)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(profiles, forKey: .profiles)
        try container.encode(activeID, forKey: .activeID)
    }

    // MARK: - Reading

    /// The profile in use. Never nil while the invariants hold.
    public var active: GymProfile {
        profiles.first(where: { $0.id == activeID }) ?? profiles[0]
    }

    /// Equipment available at the active location.
    public var availableEquipment: Set<Equipment> {
        active.equipment
    }

    public func profile(id: UUID) -> GymProfile? {
        profiles.first(where: { $0.id == id })
    }

    // MARK: - Locations

    /// Makes `id` the active location. Unknown ids are ignored.
    public mutating func select(_ id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeID = id
    }

    /// Appends a location, makes it active and returns it.
    @discardableResult
    public mutating func add(
        name: String,
        equipment: Set<Equipment> = Set(Equipment.allCases)
    ) -> GymProfile {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = GymProfile(
            name: trimmed.isEmpty ? Self.defaultProfileName : trimmed,
            equipment: equipment
        )
        profiles.append(profile)
        activeID = profile.id
        return profile
    }

    /// Adds a preset location with its equipment and weight defaults, makes it
    /// active and returns it.
    @discardableResult
    public mutating func add(_ preset: GymPreset) -> GymProfile {
        let profile = preset.makeProfile()
        profiles.append(profile)
        activeID = profile.id
        return profile
    }

    /// Renames a location, ignoring blank names and unknown ids.
    public mutating func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            let index = profiles.firstIndex(where: { $0.id == id })
        else { return }
        profiles[index].name = trimmed
    }

    /// Removes a location. Removing the active one selects the first remaining
    /// profile; removing the last one restores a default profile so the set is
    /// never empty. Unknown ids are ignored.
    public mutating func remove(_ id: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles.remove(at: index)
        guard !profiles.isEmpty else {
            let fallback = GymProfile(name: Self.defaultProfileName)
            profiles = [fallback]
            activeID = fallback.id
            return
        }
        if activeID == id { activeID = profiles[0].id }
    }

    // MARK: - Equipment

    /// Replaces the equipment at a location. Unknown ids are ignored.
    public mutating func setEquipment(_ equipment: Set<Equipment>, for id: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].equipment = equipment
    }

    /// Adds or removes one piece of equipment at a location.
    public mutating func toggle(_ equipment: Equipment, for id: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        if profiles[index].equipment.contains(equipment) {
            profiles[index].equipment.remove(equipment)
        } else {
            profiles[index].equipment.insert(equipment)
        }
    }

    // MARK: - Weight settings

    /// Updates the Fitbod-style weight settings at a location. Invalid values
    /// (non-finite, negative weights or a non-positive increment) are ignored.
    public mutating func setWeightSettings(
        barWeightKg: Double? = nil,
        maxDumbbellKg: Double? = nil,
        weightIncrementKg: Double? = nil,
        for id: UUID
    ) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        if let barWeightKg, barWeightKg.isFinite, barWeightKg >= 0 {
            profiles[index].barWeightKg = barWeightKg
        }
        if let maxDumbbellKg, maxDumbbellKg.isFinite, maxDumbbellKg >= 0 {
            profiles[index].maxDumbbellKg = maxDumbbellKg
        }
        if let weightIncrementKg, weightIncrementKg.isFinite, weightIncrementKg > 0 {
            profiles[index].weightIncrementKg = weightIncrementKg
        }
    }
}
