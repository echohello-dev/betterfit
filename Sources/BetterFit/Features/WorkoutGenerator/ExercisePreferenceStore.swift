import Foundation

// MARK: - Exercise Recommendation Preference

/// How strongly the generator should favour an exercise.
public enum ExerciseRecommendationPreference: String, Codable, CaseIterable, Sendable {
    case normal
    case recommendMore
    case recommendLess
    case neverRecommend
}

// MARK: - Exercise Preference Store

/// UserDefaults-backed store for per-exercise recommendation preferences.
/// Keys are normalized (lowercased, trimmed) exercise names.
public final class ExercisePreferenceStore {
    private let defaults: UserDefaults
    private let storageKey = "betterfit.exercisePreferences.v1"
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Read

    public func preference(for exerciseName: String) -> ExerciseRecommendationPreference {
        allPreferences()[Self.normalized(exerciseName)] ?? .normal
    }

    public func allPreferences() -> [String: ExerciseRecommendationPreference] {
        lock.withLock {
            guard let data = defaults.data(forKey: storageKey),
                let decoded = try? JSONDecoder().decode([String: String].self, from: data)
            else { return [:] }
            return decoded.reduce(into: [String: ExerciseRecommendationPreference]()) { result, pair in
                if let preference = ExerciseRecommendationPreference(rawValue: pair.value) {
                    result[pair.key] = preference
                }
            }
        }
    }

    // MARK: - Write

    public func setPreference(_ preference: ExerciseRecommendationPreference, for exerciseName: String) {
        lock.withLock {
            var stored = storedRaw()
            let key = Self.normalized(exerciseName)
            guard !key.isEmpty else { return }
            if preference == .normal {
                stored.removeValue(forKey: key)
            } else {
                stored[key] = preference.rawValue
            }
            persist(stored)
        }
    }

    public func reset() {
        lock.withLock { defaults.removeObject(forKey: storageKey) }
    }

    // MARK: - Helpers

    static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func storedRaw() -> [String: String] {
        guard let data = defaults.data(forKey: storageKey),
            let decoded = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return decoded
    }

    private func persist(_ stored: [String: String]) {
        if stored.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
