import Foundation

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else { fatalError(message) }
}

func readVideo(_ url: URL) throws -> Data {
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    require(data.count > 1_000 && data.dropFirst(4).starts(with: "ftyp".utf8),
            "Invalid MP4 header in \(url.lastPathComponent)")
    return data
}

func readPoster(_ url: URL) throws -> Data {
    let data = try Data(contentsOf: url)
    require(data.starts(with: [0xFF, 0xD8, 0xFF]) && Array(data.suffix(2)) == [0xFF, 0xD9],
            "Invalid or incomplete JPEG poster \(url.lastPathComponent)")
    return data
}

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let resources = URL(fileURLWithPath: CommandLine.arguments[2])
let entries = try JSONDecoder().decode([ExerciseDemoEntry].self, from: Data(contentsOf: source))
require(entries.count == 25, "Expected 25 authored movements")
require(Set(entries.map(\.slug)).count == entries.count, "Duplicate movement slugs")
let templates = ExerciseTemplate.allTemplates
let coveredSlugs = Set(templates.compactMap { ExerciseDemoCatalog.entry(for: $0.name, in: entries)?.slug })
require(coveredSlugs == Set(entries.map(\.slug)), "Every shipped rig must be reachable from the exercise catalogue")
let incline = ExerciseDemoCatalog.entry(for: "Incline Dumbbell Press", in: entries)
require(incline?.slug == ExerciseDemoCatalog.entry(for: "Dumbbell Incline Bench Press", in: entries)?.slug,
        "The incline press aliases must share one authored movement")
for unsupported in [
    "Front Squat", "Goblet Squat", "Bodyweight Squat", "Bulgarian Split Squat",
    "Cable Curl", "Dumbbell Bicep Curl", "Dumbbell Bench Press", "Reverse Curl"
] {
    require(ExerciseDemoCatalog.entry(for: unsupported, in: entries) == nil,
            "Incorrect demo inherited by \(unsupported)")
}
require(ExerciseDemoCatalog.entry(for: "pull-up", in: entries)?.slug == "pull-up", "Punctuation alias mismatch")
require(ExerciseDemoCatalog.entry(for: " LEG CURL ", in: entries)?.slug == "leg-curl", "Normalization mismatch")
require(ExerciseDemoCatalog.entry(for: "Calf Raises", in: entries)?.slug == "calf-raise",
        "Workout-plan plural mismatch")
require(ExerciseDemoCatalog.entry(for: "Tricep Pushdowns", in: entries)?.slug == "cable-tricep-pushdown",
        "Missing rig for the workout-plan name")
require(ExerciseDemoCatalog.entry(for: "Band Tricep Pushdown", in: entries) == nil,
        "A band pushdown must not inherit the cable rig")
require(entries.filter { $0.generated != nil }.count == 8, "Generated-video availability drift")
for entry in entries {
    for name in [entry.slug] + entry.names {
        require(ExerciseDemoCatalog.entry(for: name, in: entries)?.slug == entry.slug,
                "Name or alias \(name) does not resolve to \(entry.slug)")
    }

    for style in [ExerciseDemoStyle.ink, .toon] {
        let name = "\(style.rawValue)-\(entry.slug)"
        let lightVideo = try readVideo(resources.appendingPathComponent("\(name).mp4"))
        let darkVideo = try readVideo(resources.appendingPathComponent("dark-\(name).mp4"))
        let lightPoster = try readPoster(resources.appendingPathComponent("\(name).jpg"))
        let darkPoster = try readPoster(resources.appendingPathComponent("dark-\(name).jpg"))
        require(lightVideo != darkVideo, "Light and dark clips are identical for \(name)")
        require(lightPoster != darkPoster, "Light and dark posters are identical for \(name)")
    }
    if let generated = entry.generated {
        let bundled = resources.appendingPathComponent("generated-\(entry.slug).mp4")
        let legacy = resources.deletingLastPathComponent().appendingPathComponent("Videos/\(generated).mp4")
        guard let video = [bundled, legacy].first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            fatalError("Missing generated video for \(entry.slug)")
        }
        _ = try readVideo(video)
    }
}
print("PASS: all \(coveredSlugs.count) rig movements and aliases resolve, "
    + "with \(entries.count * 4) light and dark clip/poster pairs and no incorrect variant matches")
