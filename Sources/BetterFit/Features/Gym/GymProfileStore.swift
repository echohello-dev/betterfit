import Foundation

/// Reads and writes the saved gym locations.
///
/// Storage is a single JSON blob in `UserDefaults`, matching how the other
/// device-local preferences (weight unit, appearance, theme) are kept.
public struct GymProfileStore {
    public static let storageKey = "betterfit.gym.profiles"

    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = Self.storageKey) {
        self.defaults = defaults
        self.key = key
    }

    /// Returns the stored set, or a single default location when nothing is
    /// stored or the stored value cannot be read.
    public func load() -> GymProfileSet {
        guard let data = defaults.data(forKey: key),
            let decoded = try? JSONDecoder().decode(GymProfileSet.self, from: data)
        else {
            return GymProfileSet()
        }
        return decoded
    }

    /// Writes the set. Returns false when the value could not be encoded.
    @discardableResult
    public func save(_ set: GymProfileSet) -> Bool {
        guard let data = try? JSONEncoder().encode(set) else { return false }
        defaults.set(data, forKey: key)
        return true
    }
}
