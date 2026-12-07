import Testing
@testable import BetterFit

struct ExerciseTemplateTests {
    @Test func findsCanonicalExerciseByAlias() {
        let matches = ExerciseTemplate.search("  dumbbell incline bench press ")
        #expect(matches.map(\.name) == ["Incline Dumbbell Press"])
        #expect(ExerciseTemplate.search("push up").map(\.name) == ["Push-up"])
        #expect(ExerciseTemplate.search("farmer carry").map(\.name) == ["Farmer's Carry"])
    }

    @Test func keepsEquipmentAndMusclesSpecificToEachVariation() throws {
        let barbell = try #require(ExerciseTemplate.search("bench press").first { $0.name == "Bench Press" })
        let dumbbell = try #require(ExerciseTemplate.search("bench press").first { $0.name == "Dumbbell Bench Press" })
        let goblet = try #require(ExerciseTemplate.search("goblet squat").first)
        #expect(barbell.equipmentRequired == .barbell)
        #expect(dumbbell.equipmentRequired == .dumbbell)
        #expect(goblet.category == .legs)
        #expect(goblet.muscleGroups == [.quads, .glutes])
        #expect(ExerciseTemplate.search("quads").contains(goblet))
    }

    @Test func builtInNamesAndIdentifiersAreUnique() {
        let templates = ExerciseTemplate.allTemplates
        #expect(Set(templates.map(\.name)).count == templates.count)
        #expect(Set(templates.map(\.id)).count == templates.count)
    }
}
