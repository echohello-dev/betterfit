import XCTest
@testable import BetterFit

final class SetTypeAndExertionTests: XCTestCase {

    // MARK: - SetType

    func testSetTypeMetadata() {
        XCTAssertEqual(SetType.allCases, [.warmup, .normal, .dropSet, .failure])
        XCTAssertEqual(SetType.warmup.badgeLabel, "W")
        XCTAssertEqual(SetType.normal.badgeLabel, "•")
        XCTAssertEqual(SetType.dropSet.badgeLabel, "D")
        XCTAssertEqual(SetType.failure.badgeLabel, "F")

        XCTAssertEqual(SetType.warmup.displayName, "Warm-up")
        XCTAssertEqual(SetType.normal.displayName, "Working")
        XCTAssertEqual(SetType.dropSet.displayName, "Drop set")
        XCTAssertEqual(SetType.failure.displayName, "Failure")
    }

    func testSetTypeCodableRoundTrip() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for type in SetType.allCases {
            let data = try encoder.encode(type)
            let decoded = try decoder.decode(SetType.self, from: data)
            XCTAssertEqual(decoded, type)
        }
        XCTAssertEqual(SetType.warmup.rawValue, "warmup")
        XCTAssertEqual(SetType.normal.rawValue, "normal")
        XCTAssertEqual(SetType.dropSet.rawValue, "dropSet")
        XCTAssertEqual(SetType.failure.rawValue, "failure")
    }

    // MARK: - ExerciseSet

    func testExerciseSetDefaultsToNormalAndAcceptsCustomType() {
        let plain = ExerciseSet(reps: 10, weight: 135)
        XCTAssertEqual(plain.setType, .normal)

        let warmup = ExerciseSet(reps: 10, weight: 45, setType: .warmup)
        XCTAssertEqual(warmup.setType, .warmup)
        XCTAssertNotEqual(warmup, plain)
    }

    func testExerciseSetLegacyJSONDecodesWithoutSetType() throws {
        let json = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "reps": 8,
          "weight": 135,
          "isCompleted": true,
          "autoTracked": false
        }
        """
        let set = try JSONDecoder().decode(ExerciseSet.self, from: Data(json.utf8))

        XCTAssertEqual(set.id.uuidString.lowercased(), "11111111-1111-1111-1111-111111111111")
        XCTAssertEqual(set.reps, 8)
        XCTAssertEqual(set.weight ?? 0, 135, accuracy: 0.0001)
        XCTAssertTrue(set.isCompleted)
        XCTAssertFalse(set.autoTracked)
        XCTAssertEqual(set.setType, .normal)
    }

    func testExerciseSetNullSetTypeDecodesAsNormal() throws {
        let json = """
        {
          "id": "22222222-2222-2222-2222-222222222222",
          "reps": 5,
          "isCompleted": false,
          "autoTracked": false,
          "setType": null
        }
        """
        let set = try JSONDecoder().decode(ExerciseSet.self, from: Data(json.utf8))

        XCTAssertNil(set.weight)
        XCTAssertEqual(set.setType, .normal)
    }

    func testExerciseSetEncodesSetTypeAndRoundTrips() throws {
        let original = ExerciseSet(reps: 6, weight: 225, isCompleted: true, setType: .dropSet)
        let data = try JSONEncoder().encode(original)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["setType"] as? String, "dropSet")

        let decoded = try JSONDecoder().decode(ExerciseSet.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    // MARK: - ExertionRating

    func testExertionRatingMetadata() {
        XCTAssertEqual(ExertionRating.allCases, [.easy, .ideal, .hard, .maxEffort])
        XCTAssertEqual(ExertionRating.easy.rawValue, 1)
        XCTAssertEqual(ExertionRating.ideal.rawValue, 2)
        XCTAssertEqual(ExertionRating.hard.rawValue, 3)
        XCTAssertEqual(ExertionRating.maxEffort.rawValue, 4)

        XCTAssertEqual(ExertionRating.easy.displayName, "Easy")
        XCTAssertEqual(ExertionRating.ideal.displayName, "Ideal")
        XCTAssertEqual(ExertionRating.hard.displayName, "Hard")
        XCTAssertEqual(ExertionRating.maxEffort.displayName, "Max effort")

        XCTAssertEqual(ExertionRating.easy.detail, "Could do 4+ more reps")
        XCTAssertEqual(ExertionRating.ideal.detail, "Challenging, 2–3 reps left")
        XCTAssertEqual(ExertionRating.hard.detail, "1 rep left in reserve")
        XCTAssertEqual(ExertionRating.maxEffort.detail, "0 reps left / failure")

        XCTAssertEqual(ExertionRating.easy.title, "Easy")
        XCTAssertEqual(ExertionRating.easy.subtitle, "Could do 4+ more reps")
    }

    func testExertionRatingCodableRoundTrip() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for rating in ExertionRating.allCases {
            let data = try encoder.encode(rating)
            let decoded = try decoder.decode(ExertionRating.self, from: data)
            XCTAssertEqual(decoded, rating)
        }
        XCTAssertEqual(try decoder.decode(ExertionRating.self, from: Data("3".utf8)), .hard)
    }

    // MARK: - WorkoutExercise

    func testWorkoutExerciseDefaultExertionIsNil() {
        let exercise = Exercise(
            name: "Bench Press",
            equipmentRequired: .barbell,
            muscleGroups: [.chest]
        )
        let workoutExercise = WorkoutExercise(exercise: exercise)
        XCTAssertNil(workoutExercise.exertionRating)

        let rated = WorkoutExercise(exercise: exercise, exertionRating: .hard)
        XCTAssertEqual(rated.exertionRating, .hard)
    }

    func testWorkoutExerciseLegacyJSONDecodesWithoutExertionRating() throws {
        let json = """
        {
          "id": "33333333-3333-3333-3333-333333333333",
          "exercise": {
            "id": "44444444-4444-4444-4444-444444444444",
            "name": "Bench Press",
            "equipmentRequired": "barbell",
            "muscleGroups": ["chest", "triceps"]
          },
          "sets": [
            {
              "id": "55555555-5555-5555-5555-555555555555",
              "reps": 10,
              "weight": 135,
              "isCompleted": true,
              "autoTracked": false
            }
          ],
          "notes": "Pause at chest"
        }
        """
        let decoded = try JSONDecoder().decode(WorkoutExercise.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.id.uuidString.lowercased(), "33333333-3333-3333-3333-333333333333")
        XCTAssertEqual(decoded.exercise.name, "Bench Press")
        XCTAssertEqual(decoded.sets.count, 1)
        XCTAssertEqual(decoded.sets[0].setType, .normal)
        XCTAssertEqual(decoded.notes, "Pause at chest")
        XCTAssertNil(decoded.exertionRating)
    }

    func testWorkoutExerciseExertionRatingRoundTrip() throws {
        let exercise = Exercise(
            name: "Squat",
            equipmentRequired: .barbell,
            muscleGroups: [.quads, .glutes]
        )
        let original = WorkoutExercise(
            exercise: exercise,
            sets: [ExerciseSet(reps: 5, weight: 225, isCompleted: true, setType: .normal)],
            notes: "Belt on",
            exertionRating: .maxEffort
        )
        let data = try JSONEncoder().encode(original)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["exertionRating"] as? Int, 4)

        let decoded = try JSONDecoder().decode(WorkoutExercise.self, from: data)
        XCTAssertEqual(decoded, original)
    }

    func testWorkoutExerciseDecodesNumericExertionRating() throws {
        let json = """
        {
          "id": "66666666-6666-6666-6666-666666666666",
          "exercise": {
            "id": "77777777-7777-7777-7777-777777777777",
            "name": "Deadlift",
            "equipmentRequired": "barbell",
            "muscleGroups": ["back"]
          },
          "sets": [],
          "exertionRating": 3
        }
        """
        let decoded = try JSONDecoder().decode(WorkoutExercise.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.exertionRating, .hard)
    }

    // MARK: - ExerciseNoteStore

    func testExerciseNoteStorePersistsNormalizedNotes() throws {
        let suite = "ExerciseNoteStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ExerciseNoteStore(userDefaults: defaults)
        XCTAssertEqual(store.note(for: "Bench Press"), "")

        store.setNote("  Keep elbows tucked  ", for: "Bench Press")
        XCTAssertEqual(store.note(for: "bench press"), "Keep elbows tucked")
        XCTAssertEqual(store.note(for: "  BENCH PRESS  "), "Keep elbows tucked")
        XCTAssertEqual(store.note(for: "Squat"), "")
        XCTAssertEqual(
            defaults.string(forKey: ExerciseNoteStore.keyPrefix + "bench press"),
            "Keep elbows tucked"
        )

        let reloaded = ExerciseNoteStore(userDefaults: defaults)
        XCTAssertEqual(reloaded.note(for: "Bench Press"), "Keep elbows tucked")
    }

    func testExerciseNoteStoreClearsBlankNotesAndIgnoresBlankNames() throws {
        let suite = "ExerciseNoteStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ExerciseNoteStore(userDefaults: defaults)
        store.setNote("Brace hard", for: "Squat")
        XCTAssertEqual(store.note(for: "squat"), "Brace hard")

        store.setNote("   \n\t ", for: "Squat")
        XCTAssertEqual(store.note(for: "squat"), "")
        XCTAssertNil(defaults.string(forKey: ExerciseNoteStore.keyPrefix + "squat"))

        store.setNote("Should not store", for: "   ")
        XCTAssertEqual(store.note(for: ""), "")
        XCTAssertEqual(store.note(for: "   "), "")
    }

}

final class PreviousPerformanceTests: XCTestCase {

    // MARK: - Previous Performance

    func testPreviousPerformanceReturnsMostRecentCompletedWorkout() {
        let olderDate = Date(timeIntervalSince1970: 1_000)
        let newerDate = Date(timeIntervalSince1970: 2_000)

        let older = makeWorkout(
            date: olderDate,
            sets: [ExerciseSet(reps: 5, weight: 185, isCompleted: true)]
        )
        let newer = makeWorkout(
            date: newerDate,
            sets: [
                ExerciseSet(reps: 10, weight: 135, isCompleted: true),
                ExerciseSet(reps: 5, weight: 185, isCompleted: true),
                ExerciseSet(reps: 1, weight: 225, isCompleted: false)
            ]
        )

        let result = ExerciseNoteStore.previousPerformance(
            for: "Bench Press",
            in: [older, newer]
        )

        XCTAssertEqual(result?.date, newerDate)
        XCTAssertEqual(result?.sets.count, 2)
        XCTAssertEqual(result?.sets.map(\.weight), [135, 185])
        XCTAssertEqual(result?.bestSet?.weight ?? 0, 185, accuracy: 0.0001)
        XCTAssertEqual(result?.bestSet?.reps, 5)

        let aliasResult = PreviousExercisePerformance.previousPerformance(
            for: "Bench Press",
            in: [older, newer]
        )
        XCTAssertEqual(aliasResult, result)
    }

    func testPreviousPerformanceSkipsIncompleteAndEmptyWorkouts() {
        let oldDate = Date(timeIntervalSince1970: 1_000)
        let skippedIncompleteDate = Date(timeIntervalSince1970: 2_000)
        let skippedUncompletedSetsDate = Date(timeIntervalSince1970: 3_000)

        let oldWorkout = makeWorkout(
            date: oldDate,
            isCompleted: true,
            sets: [ExerciseSet(reps: 8, weight: 135, isCompleted: true)]
        )
        let incompleteWorkout = makeWorkout(
            date: skippedIncompleteDate,
            isCompleted: false,
            sets: [ExerciseSet(reps: 8, weight: 185, isCompleted: true)]
        )
        let uncompletedSetsWorkout = makeWorkout(
            date: skippedUncompletedSetsDate,
            isCompleted: true,
            sets: [ExerciseSet(reps: 8, weight: 205, isCompleted: false)]
        )

        let result = ExerciseNoteStore.previousPerformance(
            for: "Bench Press",
            in: [incompleteWorkout, uncompletedSetsWorkout, oldWorkout]
        )

        XCTAssertEqual(result?.date, oldDate)
        XCTAssertEqual(result?.sets.count, 1)
        XCTAssertEqual(result?.bestSet?.weight ?? 0, 135, accuracy: 0.0001)
    }

    func testPreviousPerformanceMatchesNameCaseInsensitively() {
        let date = Date(timeIntervalSince1970: 4_000)
        let workout = makeWorkout(
            date: date,
            sets: [ExerciseSet(reps: 6, weight: 100, isCompleted: true)],
            exerciseName: "Incline Bench Press"
        )

        let result = ExerciseNoteStore.previousPerformance(
            for: "  incline bench press  ",
            in: [workout]
        )
        XCTAssertEqual(result?.date, date)
        XCTAssertEqual(result?.sets.count, 1)
    }

    func testPreviousPerformanceExcludesWorkoutID() {
        let olderDate = Date(timeIntervalSince1970: 1_000)
        let newerDate = Date(timeIntervalSince1970: 2_000)
        let older = makeWorkout(
            date: olderDate,
            sets: [ExerciseSet(reps: 5, weight: 185, isCompleted: true)]
        )
        let newerID = UUID()
        let newer = makeWorkout(
            id: newerID,
            date: newerDate,
            sets: [ExerciseSet(reps: 5, weight: 225, isCompleted: true)]
        )

        let result = ExerciseNoteStore.previousPerformance(
            for: "Bench Press",
            in: [older, newer],
            excludingWorkoutID: newerID
        )

        XCTAssertEqual(result?.date, olderDate)
        XCTAssertEqual(result?.bestSet?.weight ?? 0, 185, accuracy: 0.0001)
    }

    func testPreviousPerformanceReturnsNilWhenNoMatch() {
        let workout = makeWorkout(
            date: Date(timeIntervalSince1970: 1_000),
            sets: [ExerciseSet(reps: 5, weight: 225, isCompleted: true)],
            exerciseName: "Squat"
        )

        XCTAssertNil(ExerciseNoteStore.previousPerformance(for: "Bench Press", in: [workout]))
        XCTAssertNil(ExerciseNoteStore.previousPerformance(for: "Bench Press", in: []))
        XCTAssertNil(ExerciseNoteStore.previousPerformance(for: "  ", in: [workout]))
    }

    func testPreviousPerformanceBestSetTieBreaksByReps() {
        let workout = makeWorkout(
            date: Date(timeIntervalSince1970: 1_000),
            sets: [
                ExerciseSet(reps: 5, weight: 185, isCompleted: true),
                ExerciseSet(reps: 8, weight: 185, isCompleted: true),
                ExerciseSet(reps: 2, weight: 185, isCompleted: true)
            ]
        )

        let result = ExerciseNoteStore.previousPerformance(for: "Bench Press", in: [workout])
        XCTAssertEqual(result?.bestSet?.reps, 8)
    }

    func testPreviousPerformanceAggregatesMatchingExerciseEntries() {
        let date = Date(timeIntervalSince1970: 1_000)
        let workout = Workout(
            name: "Upper",
            exercises: [
                WorkoutExercise(
                    exercise: makeExercise(named: "Bench Press"),
                    sets: [ExerciseSet(reps: 10, weight: 135, isCompleted: true)]
                ),
                WorkoutExercise(
                    exercise: makeExercise(named: "bench press"),
                    sets: [
                        ExerciseSet(reps: 5, weight: 185, isCompleted: true),
                        ExerciseSet(reps: 5, weight: 205, isCompleted: false)
                    ]
                )
            ],
            date: date,
            isCompleted: true
        )

        let result = ExerciseNoteStore.previousPerformance(for: "Bench Press", in: [workout])
        XCTAssertEqual(result?.sets.count, 2)
        XCTAssertEqual(result?.bestSet?.weight ?? 0, 185, accuracy: 0.0001)
    }

    // MARK: - Helpers

    private func makeExercise(named name: String) -> Exercise {
        Exercise(
            name: name,
            equipmentRequired: .barbell,
            muscleGroups: [.chest]
        )
    }

    private func makeWorkout(
        id: UUID = UUID(),
        date: Date,
        isCompleted: Bool = true,
        sets: [ExerciseSet],
        exerciseName: String = "Bench Press"
    ) -> Workout {
        Workout(
            id: id,
            name: "Session",
            exercises: [
                WorkoutExercise(
                    exercise: makeExercise(named: exerciseName),
                    sets: sets
                )
            ],
            date: date,
            isCompleted: isCompleted
        )
    }
}
