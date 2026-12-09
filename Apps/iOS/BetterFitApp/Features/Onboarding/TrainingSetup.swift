import BetterFit
import Foundation

struct TrainingSetup: Codable {
    static let storageKey = "betterfit.trainingSetup"

    var goal: TrainingGoal = .generalFitness
    var isNewToTraining = true
    var daysPerWeek = 3
    var split = Split.fullBody
    var startDate: Date?

    enum Split: String, Codable, CaseIterable {
        case fullBody = "Full body"
        case upperLower = "Upper / lower"
        case pushPullLegs = "Push / pull / legs"

        var workoutTypes: [WorkoutType] {
            switch self {
            case .fullBody: [.fullBody]
            case .upperLower: [.upper, .lower]
            case .pushPullLegs: [.push, .pull, .legs]
            }
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> TrainingSetup? {
        guard let data = defaults.data(forKey: storageKey),
              var setup = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        if setup.startDate == nil {
            setup.startDate = .now
            setup.save(to: defaults)
        }
        return setup
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    func workoutType(onDayOffset offset: Int) -> WorkoutType? {
        guard offset >= 0 else { return nil }
        let days = min(max(daysPerWeek, 1), 7)
        let daysOfWeek = (0..<days).map { $0 * 7 / days }
        guard let withinWeek = daysOfWeek.firstIndex(of: offset % 7) else { return nil }
        let session = offset / 7 * days + withinWeek
        let types = split.workoutTypes
        return types[session % types.count]
    }

    func exercises(for type: WorkoutType, equipment: Set<Equipment>) -> [PlannedExercise] {
        let groups: [ExerciseCategory]
        switch type {
        case .push: groups = [.push]
        case .pull: groups = [.pull]
        case .legs, .lower: groups = [.legs]
        case .upper: groups = [.push, .pull]
        default: groups = [.legs, .push, .pull]
        }
        let repRange = goal.repRange
        let reps = isNewToTraining ? repRange.upperBound : (repRange.lowerBound + repRange.upperBound) / 2
        return groups.flatMap { group in
            Self.starterExercises
                .filter { $0.category == group && equipment.contains($0.equipment) }
                .prefix(groups.count == 1 ? 4 : 2)
                .map { preset in
                    PlannedExercise(
                        name: preset.name,
                        category: group,
                        sets: isNewToTraining ? 2 : 3,
                        reps: String(reps),
                        muscleGroups: preset.muscles,
                        equipmentRequired: preset.equipment
                    )
                }
        }
    }

    private struct StarterExercise {
        let name: String
        let category: ExerciseCategory
        let equipment: Equipment
        let muscles: [String]

        init(_ name: String, _ category: ExerciseCategory, _ equipment: Equipment, muscles: [String]) {
            self.name = name
            self.category = category
            self.equipment = equipment
            self.muscles = muscles
        }
    }

    private static let starterExercises: [StarterExercise] = [
        .init("Goblet squat", .legs, .dumbbell, muscles: ["Quads", "Glutes"]),
        .init("Bodyweight squat", .legs, .bodyweight, muscles: ["Quads", "Glutes"]),
        .init("Romanian deadlift", .legs, .barbell, muscles: ["Hamstrings", "Glutes"]),
        .init("Kettlebell deadlift", .legs, .kettlebell, muscles: ["Hamstrings", "Glutes"]),
        .init("Leg press", .legs, .machine, muscles: ["Quads", "Glutes"]),
        .init("Bench press", .push, .barbell, muscles: ["Chest", "Triceps"]),
        .init("Push-up", .push, .bodyweight, muscles: ["Chest", "Triceps"]),
        .init("Dumbbell shoulder press", .push, .dumbbell, muscles: ["Shoulders", "Triceps"]),
        .init("Band chest press", .push, .bands, muscles: ["Chest", "Triceps"]),
        .init("Dumbbell row", .pull, .dumbbell, muscles: ["Back", "Biceps"]),
        .init("Prone Y raise", .pull, .bodyweight, muscles: ["Back", "Shoulders"]),
        .init("Cable row", .pull, .cable, muscles: ["Back", "Biceps"]),
        .init("Band row", .pull, .bands, muscles: ["Back", "Biceps"]),
        .init("Pull-up", .pull, .other, muscles: ["Back", "Biceps"])
    ]
}
