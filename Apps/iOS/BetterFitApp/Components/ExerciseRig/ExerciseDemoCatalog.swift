import Foundation

// MARK: - Display Modes

enum ExerciseDemoStyle: String, CaseIterable, Identifiable {
    case ink
    case toon
    case model3D = "3d"
    case generated

    static let storageKey = "betterfit.exerciseDemoStyle"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ink: return "Ink illustration"
        case .toon: return "Cel shaded"
        case .model3D: return "3D Model"
        case .generated: return "Generated video"
        }
    }

    var badge: String {
        switch self {
        case .ink: return "INK"
        case .toon: return "CEL SHADED"
        case .model3D: return "3D"
        case .generated: return "VIDEO"
        }
    }
}

// MARK: - Independently Authored Catalogue

struct ExerciseDemoEntry: Decodable {
    let slug: String
    let names: [String]
    let generated: String?

    func videoURL(style: ExerciseDemoStyle, dark: Bool = false, bundle: Bundle = .main) -> URL? {
        if style == .model3D { return nil }
        if style == .generated {
            guard let generated else { return nil }
            return bundle.url(forResource: "generated-\(slug)", withExtension: "mp4")
                ?? bundle.url(forResource: "generated-\(slug)", withExtension: "mp4", subdirectory: "ExerciseDemos")
                ?? bundle.url(forResource: generated, withExtension: "mp4")
                ?? bundle.url(forResource: generated, withExtension: "mp4", subdirectory: "Videos")
        }
        return rigURL(style: style, dark: dark, fileExtension: "mp4", bundle: bundle)
    }

    func posterURL(style: ExerciseDemoStyle, dark: Bool = false, bundle: Bundle = .main) -> URL? {
        if style == .model3D { return nil }
        return rigURL(style: style, dark: dark, fileExtension: "jpg", bundle: bundle)
    }

    private func rigURL(style: ExerciseDemoStyle, dark: Bool, fileExtension: String, bundle: Bundle) -> URL? {
        let name = "\(style.rawValue)-\(slug)"
        func resourceURL(_ name: String) -> URL? {
            bundle.url(forResource: name, withExtension: fileExtension)
                ?? bundle.url(forResource: name, withExtension: fileExtension, subdirectory: "ExerciseDemos")
        }
        return (dark ? resourceURL("dark-\(name)") : nil) ?? resourceURL(name)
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
