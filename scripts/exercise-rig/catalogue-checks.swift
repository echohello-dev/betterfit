import Foundation

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else { fatalError(message) }
}

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let resources = URL(fileURLWithPath: CommandLine.arguments[2])
let entries = try JSONDecoder().decode([ExerciseDemoEntry].self, from: Data(contentsOf: source))
require(entries.count == 25, "Expected 25 authored movements")
require(Set(entries.map(\.slug)).count == entries.count, "Duplicate movement slugs")
let templates = ExerciseTemplate.allTemplates
for exercise in templates {
    require(ExerciseDemoCatalog.entry(for: exercise.name, in: entries) != nil, "Missing \(exercise.name)")
}
let incline = ExerciseDemoCatalog.entry(for: "Incline Dumbbell Press", in: entries)
require(incline?.slug == ExerciseDemoCatalog.entry(for: "Dumbbell Incline Bench Press", in: entries)?.slug,
        "The incline press aliases must share one authored movement")
for unsupported in ["Front Squat", "Bulgarian Split Squat", "Cable Curl", "Dumbbell Bench Press", "Reverse Curl"] {
    require(ExerciseDemoCatalog.entry(for: unsupported, in: entries) == nil, "Incorrect demo inherited by \(unsupported)")
}
require(ExerciseDemoCatalog.entry(for: "pull-up", in: entries)?.slug == "pull-up", "Punctuation alias mismatch")
require(ExerciseDemoCatalog.entry(for: " LEG CURL ", in: entries)?.slug == "leg-curl", "Normalization mismatch")
require(ExerciseDemoCatalog.entry(for: "Calf Raises", in: entries)?.slug == "calf-raise", "Workout-plan plural mismatch")
require(entries.filter { $0.generated != nil }.count == 8, "Generated-video availability drift")
for entry in entries {
    for style in [ExerciseDemoStyle.ink, .toon] {
        let video = resources.appendingPathComponent("\(style.rawValue)-\(entry.slug).mp4")
        let poster = resources.appendingPathComponent("\(style.rawValue)-\(entry.slug).jpg")
        let data = try Data(contentsOf: video, options: .mappedIfSafe)
        require(data.count > 1_000, "Empty video \(video.lastPathComponent)")
        let jpeg = try Data(contentsOf: poster)
        require(jpeg.starts(with: [0xFF, 0xD8, 0xFF]), "Invalid JPEG poster \(poster.lastPathComponent)")
    }
    if let generated = entry.generated {
        let bundled = resources.appendingPathComponent("generated-\(entry.slug).mp4")
        let legacy = resources.deletingLastPathComponent().appendingPathComponent("Videos/\(generated).mp4")
        require([bundled, legacy].contains { FileManager.default.fileExists(atPath: $0.path) },
                "Missing generated video for \(entry.slug)")
    }
}
print("PASS: \(templates.count) workout templates, \(entries.count) exact-name movements, "
    + "\(entries.count * 2) bundled rig loops and posters, and rejected incorrect variants")
