import Foundation

// MARK: - Display Modes

enum ExerciseDemoStyle: String, CaseIterable, Identifiable {
    case ink, toon, generated

    static let storageKey = "betterfit.exerciseDemoStyle"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ink: return "Ink illustration"
        case .toon: return "Cel shaded"
        case .generated: return "Generated video"
        }
    }

    var badge: String {
        switch self {
        case .ink: return "INK"
        case .toon: return "CEL SHADED"
        case .generated: return "VIDEO"
        }
    }
}

// MARK: - Independently Authored Catalogue

struct ExerciseDemoEntry: Decodable {
    let slug: String
    let names: [String]
    let generated: String?

    func videoURL(style: ExerciseDemoStyle, bundle: Bundle = .main) -> URL? {
        if style == .generated {
            guard let generated else { return nil }
            return bundle.url(forResource: "generated-\(slug)", withExtension: "mp4")
                ?? bundle.url(forResource: "generated-\(slug)", withExtension: "mp4", subdirectory: "ExerciseDemos")
                ?? bundle.url(forResource: generated, withExtension: "mp4")
                ?? bundle.url(forResource: generated, withExtension: "mp4", subdirectory: "Videos")
        }
        let name = "\(style.rawValue)-\(slug)"
        return bundle.url(forResource: name, withExtension: "mp4")
            ?? bundle.url(forResource: name, withExtension: "mp4", subdirectory: "ExerciseDemos")
    }

    func posterURL(style: ExerciseDemoStyle, bundle: Bundle = .main) -> URL? {
        let name = "\(style.rawValue)-\(slug)"
        return bundle.url(forResource: name, withExtension: "jpg")
            ?? bundle.url(forResource: name, withExtension: "jpg", subdirectory: "ExerciseDemos")
    }
}

enum ExerciseDemoCatalog {
    static let entries: [ExerciseDemoEntry] = {
        guard let url = Bundle.main.url(forResource: "exercise-demos", withExtension: "json")
            ?? Bundle.main.url(forResource: "exercise-demos", withExtension: "json", subdirectory: "ExerciseDemos"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([ExerciseDemoEntry].self, from: data) else { return [] }
        return entries
    }()

    /// Exact names and aliases only: a front squat must never inherit a back-squat demo.
    static func entry(for name: String, in entries: [ExerciseDemoEntry] = ExerciseDemoCatalog.entries)
        -> ExerciseDemoEntry? {
        let normalized = normalize(name)
        return entries.first { entry in
            ([entry.slug] + entry.names).contains { normalize($0) == normalized }
        }
    }

    private static func normalize(_ name: String) -> String {
        name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
}
