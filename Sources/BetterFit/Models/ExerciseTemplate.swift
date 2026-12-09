import Foundation

// MARK: - Exercise Template Category

/// Categories used to browse the exercise library.
public enum ExerciseTemplateCategory: String, CaseIterable, Sendable {
    case chest = "Chest"
    case back = "Back"
    case shoulders = "Shoulders"
    case arms = "Arms"
    case legs = "Legs"
    case core = "Core"
    case cardio = "Cardio"
    case compound = "Full Body"
}

// MARK: - Exercise Template

public struct ExerciseTemplate: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let subtitle: String
    public let category: ExerciseTemplateCategory
    public let equipmentRequired: Equipment
    public let muscleGroups: [MuscleGroup]
    public let aliases: [String]

    public init(
        id: UUID = UUID(),
        name: String,
        subtitle: String,
        category: ExerciseTemplateCategory,
        equipmentRequired: Equipment = .barbell,
        muscleGroups: [MuscleGroup] = [],
        aliases: [String] = []
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.category = category
        self.equipmentRequired = equipmentRequired
        self.muscleGroups = muscleGroups
        self.aliases = aliases
    }
}

// MARK: - Built-in Catalogue

extension ExerciseTemplate {
    public static let allTemplates: [ExerciseTemplate] =
        catalogue(.chest, [
            .init("Bench Press", .barbell, [.chest, .triceps], ["Barbell Bench Press"]),
            .init("Incline Dumbbell Press", .dumbbell, [.chest, .shoulders], ["Dumbbell Incline Bench Press"]),
            .init("Dumbbell Incline Fly", .dumbbell, [.chest], ["Incline Dumbbell Fly"]),
            .init("Dumbbell Bench Press", .dumbbell, [.chest, .triceps], ["Flat Dumbbell Press"]),
            .init("Push-up", .bodyweight, [.chest, .triceps], ["Pushups", "Push-ups"]),
            .init("Dumbbell Fly", .dumbbell, [.chest], ["Flat Dumbbell Fly"]),
            .init("Cable Fly", .cable, [.chest], ["Cable Crossover"]),
            .init("Machine Chest Press", .machine, [.chest, .triceps], [])
        ]) + catalogue(.back, [
            .init("Deadlift", .barbell, [.back, .glutes, .hamstrings], ["Conventional Deadlift"]),
            .init("Pull Up", .bodyweight, [.lats, .biceps], ["Pullups", "Pull-ups"]),
            .init("Lat Pulldown", .cable, [.lats, .biceps], []),
            .init("Barbell Row", .barbell, [.back, .lats, .biceps], ["Bent Over Row"]),
            .init("Romanian Deadlift", .barbell, [.hamstrings, .glutes, .back], ["RDL"]),
            .init("Dumbbell Row", .dumbbell, [.lats, .back, .biceps], ["Single-arm Dumbbell Row"]),
            .init("Seated Cable Row", .cable, [.back, .lats, .biceps], ["Cable Row"]),
            .init("Chin-up", .bodyweight, [.lats, .biceps], ["Chinups", "Chin-ups"]),
            .init("Resistance Band Row", .bands, [.back, .lats, .biceps], ["Band Row"]),
            .init("Trap Bar Deadlift", .barbell, [.quads, .glutes, .back], ["Hex Bar Deadlift"])
        ]) + catalogue(.shoulders, [
            .init("Overhead Press", .barbell, [.shoulders, .triceps], ["Military Press"]),
            .init("Seated Dumbbell Front Press", .dumbbell, [.shoulders, .triceps], ["Seated Dumbbell Shoulder Press"]),
            .init("Dumbbell Lateral Raise", .dumbbell, [.shoulders], ["Lateral Raise", "Side Raise"]),
            .init("Dumbbell Rear Delt Raise", .dumbbell, [.shoulders, .back], ["Reverse Fly"]),
            .init("Cable Face Pull", .cable, [.shoulders, .traps], ["Face Pull", "Face Pulls"]),
            .init("Dumbbell Front Raise", .dumbbell, [.shoulders], []),
            .init("Band Pull-apart", .bands, [.shoulders, .back], ["Band Pullaparts"])
        ]) + catalogue(.arms, [
            .init("Bicep Curl", .barbell, [.biceps], ["Barbell Curl"]),
            .init("Seated Dumbbell Curl", .dumbbell, [.biceps], []),
            .init("Dumbbell Tricep Extension", .dumbbell, [.triceps], ["Dumbbell Triceps Extension"]),
            .init("Cable Tricep Pushdown", .cable, [.triceps], ["Cable Triceps Pushdown"]),
            .init("Dumbbell Bicep Curl", .dumbbell, [.biceps], ["Standing Dumbbell Curl"]),
            .init("Hammer Curl", .dumbbell, [.biceps, .forearms], ["Hammer Curls"]),
            .init("EZ-Bar Curl", .barbell, [.biceps], ["EZ Curl"]),
            .init("Cable Curl", .cable, [.biceps], []),
            .init("Dumbbell Skullcrusher", .dumbbell, [.triceps], ["Lying Dumbbell Tricep Extension"]),
            .init("Tricep Dips", .bodyweight, [.triceps, .chest], ["Parallel Bar Dip"])
        ]) + catalogue(.legs, [
            .init("Squat", .barbell, [.quads, .glutes], ["Back Squat"]),
            .init("Leg Press", .machine, [.quads, .glutes], []),
            .init("Leg Extension", .machine, [.quads], []),
            .init("Leg Curl", .machine, [.hamstrings], ["Lying Leg Curl"]),
            .init("Calf Raise", .bodyweight, [.calves], ["Standing Calf Raise", "Calf Raises"]),
            .init("Bodyweight Squat", .bodyweight, [.quads, .glutes], ["Air Squat"]),
            .init("Goblet Squat", .dumbbell, [.quads, .glutes], ["Dumbbell Goblet Squat"]),
            .init("Forward Lunge", .bodyweight, [.quads, .glutes], ["Lunges"]),
            .init("Dumbbell Reverse Lunge", .dumbbell, [.quads, .glutes], []),
            .init("Dumbbell Bulgarian Split Squat", .dumbbell, [.quads, .glutes], ["Rear-foot Elevated Split Squat"]),
            .init("Dumbbell Step-up", .dumbbell, [.quads, .glutes], ["Weighted Step Up"]),
            .init("Glute Bridge", .bodyweight, [.glutes, .hamstrings], []),
            .init("Barbell Hip Thrust", .barbell, [.glutes, .hamstrings], []),
            .init("Seated Calf Raise", .machine, [.calves], [])
        ]) + catalogue(.core, [
            .init("Cable Crunch", .cable, [.abs], ["Cable Crunches"]),
            .init("Cable Wood Chop", .cable, [.obliques, .abs], ["Cable Woodchop"]),
            .init("Plank", .bodyweight, [.abs], ["Front Plank"]),
            .init("Hanging Leg Raise", .bodyweight, [.abs], ["Hanging Leg Raises"]),
            .init("Dead Bug", .bodyweight, [.abs], []),
            .init("Side Plank", .bodyweight, [.obliques, .abs], []),
            .init("Pallof Press", .cable, [.obliques, .abs], ["Anti-rotation Press"]),
            .init("Bird Dog", .bodyweight, [.abs, .back], [])
        ]) + catalogue(.cardio, [
            .init("Running", .bodyweight, [.quads, .calves], []),
            .init("Rowing Machine", .machine, [.back, .quads], ["Rowing Ergometer"])
        ]) + catalogue(.compound, [
            .init("Clean and Press", .barbell, [.shoulders, .quads, .glutes], []),
            .init("Thrusters", .dumbbell, [.quads, .glutes, .shoulders], ["Dumbbell Thruster"]),
            .init("Kettlebell Swing", .kettlebell, [.glutes, .hamstrings], []),
            .init("Farmer's Carry", .dumbbell, [.forearms, .traps], ["Farmer Carry", "Farmer Walk", "Farmers Carry"])
        ])

    public static func templates(for category: ExerciseTemplateCategory) -> [ExerciseTemplate] {
        allTemplates.filter { $0.category == category }
    }

    /// Search exercise names, common aliases and muscle labels.
    public static func search(_ query: String) -> [ExerciseTemplate] {
        let term = normalized(query)
        guard !term.isEmpty else { return allTemplates }
        return allTemplates.filter { template in
            ([template.name, template.subtitle] + template.aliases).contains { normalized($0).contains(term) }
        }
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }

    private struct CatalogueItem {
        let name: String
        let equipment: Equipment
        let muscles: [MuscleGroup]
        let aliases: [String]

        init(_ name: String, _ equipment: Equipment, _ muscles: [MuscleGroup], _ aliases: [String]) {
            self.name = name
            self.equipment = equipment
            self.muscles = muscles
            self.aliases = aliases
        }
    }

    private static func catalogue(
        _ category: ExerciseTemplateCategory,
        _ items: [CatalogueItem]
    ) -> [ExerciseTemplate] {
        items.map { item in
            ExerciseTemplate(
                name: item.name, subtitle: item.muscles.isEmpty ? category.rawValue
                    : item.muscles.map { $0.rawValue.capitalized }.joined(separator: " • "),
                category: category, equipmentRequired: item.equipment, muscleGroups: item.muscles, aliases: item.aliases
            )
        }
    }
}
