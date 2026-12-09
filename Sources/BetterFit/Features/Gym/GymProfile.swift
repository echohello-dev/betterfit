import Foundation

/// A named training location and the equipment available there.
///
/// A profile is the source of truth for which exercises can be recommended.
/// `EquipmentSwapManager` is fed from the active profile.
public struct GymProfile: Identifiable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var equipment: Set<Equipment>

    public init(
        id: UUID = UUID(),
        name: String,
        equipment: Set<Equipment> = Set(Equipment.allCases)
    ) {
        self.id = id
        self.name = name
        self.equipment = equipment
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
}
