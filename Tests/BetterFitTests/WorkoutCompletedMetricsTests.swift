import Foundation
import Testing

@testable import BetterFit

struct WorkoutCompletedMetricsTests {
    private let bench = Exercise(
        name: "Bench Press",
        equipmentRequired: .barbell,
        muscleGroups: [.chest, .triceps]
    )
    private let squat = Exercise(
        name: "Back Squat",
        equipmentRequired: .barbell,
        muscleGroups: [.quads, .glutes]
    )
    private let pullup = Exercise(
        name: "Pull-ups",
        equipmentRequired: .bodyweight,
        muscleGroups: [.lats, .biceps]
    )

    // MARK: - Completed vs Unlogged Planned Sets

    @Test func partialWorkoutCountsOnlyCompletedSetsAndVolume() {
        let partialBench = WorkoutExercise(
            exercise: bench,
            sets: [
                ExerciseSet(reps: 8, weight: 60, isCompleted: true),
                ExerciseSet(reps: 6, weight: 65, isCompleted: true),
                ExerciseSet(reps: 8, weight: 60, isCompleted: false),
                ExerciseSet(reps: 8, weight: 60, isCompleted: false)
            ]
        )
        let skippedSquat = WorkoutExercise(
            exercise: squat,
            sets: [
                ExerciseSet(reps: 5, weight: 100, isCompleted: false),
                ExerciseSet(reps: 5, weight: 100, isCompleted: false),
                ExerciseSet(reps: 5, weight: 100, isCompleted: false)
            ]
        )
        let workout = Workout(
            name: "Upper / Lower",
            exercises: [partialBench, skippedSquat],
            duration: 25 * 60,
            isCompleted: true
        )

        #expect(workout.completedSetCount == 2)
        #expect(workout.plannedSetCount == 7)
        #expect(workout.completedExercises.map(\.exercise.name) == ["Bench Press"])
        #expect(workout.skippedExercises.map(\.exercise.name) == ["Back Squat"])
        #expect(partialBench.completedVolumeKilograms == 8 * 60 + 6 * 65)
        #expect(skippedSquat.completedVolumeKilograms == 0)
        #expect(workout.completedVolumeKilograms == 870)
        #expect(partialBench.bestCompletedSet?.weight == 65)
        #expect(partialBench.bestCompletedSet?.reps == 6)
        #expect(skippedSquat.bestCompletedSet == nil)
    }

    @Test func zeroLoggedWorkoutContributesZeroVolumeWithoutDiscardingPlannedList() {
        let unlogged = WorkoutExercise(
            exercise: squat,
            sets: [
                ExerciseSet(reps: 5, weight: 100, isCompleted: false),
                ExerciseSet(reps: 5, weight: 100, isCompleted: false)
            ]
        )
        let workout = Workout(
            name: "Legs A",
            exercises: [unlogged],
            duration: 120,
            isCompleted: true
        )

        #expect(workout.completedSetCount == 0)
        #expect(workout.plannedSetCount == 2)
        #expect(workout.completedExercises.isEmpty)
        #expect(workout.skippedExercises.count == 1)
        #expect(workout.completedVolumeKilograms == 0)
        #expect(workout.validDuration == 120)
    }

    @Test func bodyweightCompletedSetsAreCountedWithoutFabricatingLoadVolume() {
        let bodyweight = WorkoutExercise(
            exercise: pullup,
            sets: [
                ExerciseSet(reps: 8, weight: nil, isCompleted: true),
                ExerciseSet(reps: 10, weight: 0, isCompleted: true),
                ExerciseSet(reps: 12, weight: nil, isCompleted: false)
            ]
        )
        let workout = Workout(name: "Pull Day", exercises: [bodyweight], isCompleted: true)

        #expect(workout.completedSetCount == 2)
        #expect(workout.completedExercises.count == 1)
        #expect(workout.completedVolumeKilograms == 0)
        #expect(bodyweight.bestCompletedSet?.reps == 10)
    }

    @Test func invalidNumbersAndOverflowRemainFiniteAndNonNegative() {
        let exercise = WorkoutExercise(
            exercise: bench,
            sets: [
                ExerciseSet(reps: -5, weight: 100, isCompleted: true),
                ExerciseSet(reps: 0, weight: 100, isCompleted: true),
                ExerciseSet(reps: 8, weight: -40, isCompleted: true),
                ExerciseSet(reps: 8, weight: .nan, isCompleted: true),
                ExerciseSet(reps: 8, weight: .infinity, isCompleted: true),
                ExerciseSet(reps: 2, weight: Double.greatestFiniteMagnitude, isCompleted: true),
                ExerciseSet(reps: 5, weight: 80, isCompleted: true)
            ]
        )
        let workout = Workout(
            name: "Edge Values",
            exercises: [exercise],
            duration: -60,
            isCompleted: true
        )

        #expect(workout.completedVolumeKilograms == 400)
        #expect(workout.validDuration == 0)
        #expect(Workout(name: "NaN Duration", duration: .nan).validDuration == 0)
        #expect(Workout(name: "Inf Duration", duration: .infinity).validDuration == 0)
    }

    @Test func sequenceTotalsMatchUnitConversionAcrossWorkouts() {
        let first = Workout(
            name: "Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [
                        ExerciseSet(reps: 10, weight: 50, isCompleted: true),
                        ExerciseSet(reps: 10, weight: 50, isCompleted: false)
                    ]
                )
            ],
            duration: 1800,
            isCompleted: true
        )
        let second = Workout(
            name: "Legs",
            exercises: [
                WorkoutExercise(
                    exercise: squat,
                    sets: [
                        ExerciseSet(reps: 5, weight: 100, isCompleted: true)
                    ]
                )
            ],
            duration: 2400,
            isCompleted: true
        )

        let workouts = [first, second]
        #expect(workouts.totalCompletedVolumeKilograms == 1000)
        #expect(workouts.totalValidDuration == 4200)

        let pounds = WeightUnitSetting.lbs.convert(workouts.totalCompletedVolumeKilograms, from: .kg)
        #expect(abs(pounds - (1000 / 0.453592)) < 0.001)
    }

    // MARK: - Legacy Record Compatibility & Relaunch Persistence

    @Test func localPersistenceDecodesOlderMinimalRecordsAndRecoversAroundMalformedEntry() throws {
        let suiteName = "betterfit.tests.legacy.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let oldWorkout = Workout(
            name: "Legacy Push",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [
                        ExerciseSet(
                            reps: 8,
                            weight: 60,
                            isCompleted: true,
                            timestamp: nil,
                            autoTracked: false
                        )
                    ],
                    notes: nil
                )
            ],
            date: Date(timeIntervalSince1970: 1_700_000_000),
            duration: nil,
            isCompleted: true,
            templateId: nil
        )
        let validData = try JSONEncoder().encode(oldWorkout)
        let validJSON = try #require(JSONSerialization.jsonObject(with: validData) as? [String: Any])
        let corruptEntry: [String: Any] = ["id": "not-a-uuid", "name": 123]
        let mixedPayload = try JSONSerialization.data(withJSONObject: [validJSON, corruptEntry])
        defaults.set(mixedPayload, forKey: "bf_workouts")

        let persistence = LocalPersistenceService(userDefaults: defaults)
        let loaded = try persistence.getWorkoutsSynchronously()

        #expect(loaded.count == 1)
        #expect(loaded.first?.id == oldWorkout.id)
        #expect(loaded.first?.name == "Legacy Push")
        #expect(loaded.first?.completedVolumeKilograms == 480)
        #expect(loaded.first?.validDuration == 0)
    }

    @Test func savingAndDeletingKeepRecordsThatCannotBeDecoded() async throws {
        let suiteName = "betterfit.tests.preserve.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let unreadable: [String: Any] = ["id": "not-a-uuid", "name": "From another version"]
        defaults.set(
            try JSONSerialization.data(withJSONObject: [unreadable]), forKey: "bf_workouts")
        let persistence = LocalPersistenceService(userDefaults: defaults)

        func storedNames() throws -> [String] {
            let data = try #require(defaults.data(forKey: "bf_workouts"))
            let array = try #require(
                JSONSerialization.jsonObject(with: data) as? [[String: Any]])
            return array.compactMap { $0["name"] as? String }.sorted()
        }

        let workout = Workout(name: "New Session", isCompleted: true)
        try persistence.saveWorkoutSynchronously(workout)
        try persistence.saveWorkoutSynchronously(workout)

        #expect(try storedNames() == ["From another version", "New Session"])
        #expect(try persistence.getWorkoutsSynchronously().map(\.id) == [workout.id])

        try await persistence.deleteWorkout(workout.id)

        #expect(try storedNames() == ["From another version"])
    }

    @Test func repeatedFinishAcrossLocalRelaunchCreditsOnlyDistinctWorkoutIDs() throws {
        let suite = "betterfit.tests.repeat.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func launch() -> BetterFit {
            BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        }

        let logged = ExerciseSet(reps: 13, weight: 22.5, isCompleted: true)
        let exercises = [WorkoutExercise(exercise: bench, sets: [logged])]
        let now = Date()
        let first = Workout(name: "Push", exercises: exercises, date: now, duration: 90, isCompleted: true)
        let second = Workout(name: "Push", exercises: exercises, date: now, duration: 90, isCompleted: true)

        func verify(_ app: BetterFit, ids: Set<UUID>) {
            let history = app.getWorkoutHistory()
            #expect(history.count == ids.count)
            #expect(Set(history.map(\.id)) == ids)
            #expect(WorkoutHistorySummary(workouts: history, now: now).weekCount == ids.count)
            #expect(history.totalCompletedVolumeKilograms == 292.5 * Double(ids.count))
            #expect(app.socialManager.getUserProfile().totalWorkouts == ids.count)
            #expect(app.socialManager.getCurrentStreak() == 1)
            #expect(app.socialManager.getLongestStreak() == 1)
        }

        let app = launch()
        app.completeWorkout(first, saveToHealthKit: false)
        app.completeWorkout(first, saveToHealthKit: false)
        verify(app, ids: [first.id])
        let restored = launch()
        verify(restored, ids: [first.id])
        restored.completeWorkout(first, saveToHealthKit: false)
        verify(restored, ids: [first.id])
        restored.completeWorkout(second, saveToHealthKit: false)
        verify(launch(), ids: [first.id, second.id])
    }

    @Test func completedPartialWorkoutAndStreakSurviveImmediateRelaunch() throws {
        let suiteName = "betterfit.tests.relaunch.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let firstSession = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        let partialWorkout = Workout(
            name: "Pull Day",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [
                        ExerciseSet(reps: 8, weight: 62.5, isCompleted: true, timestamp: Date()),
                        ExerciseSet(reps: 8, weight: 62.5, isCompleted: false)
                    ]
                ),
                WorkoutExercise(
                    exercise: squat,
                    sets: [
                        ExerciseSet(reps: 5, weight: 120, isCompleted: false)
                    ]
                )
            ],
            date: Date(),
            duration: 19 * 60,
            isCompleted: true
        )

        firstSession.completeWorkout(partialWorkout, saveToHealthKit: false)

        // Simulate immediate cold relaunch without waiting on background Tasks.
        let relaunched = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        let history = relaunched.getWorkoutHistory()

        #expect(history.count == 1)
        #expect(history.first?.id == partialWorkout.id)
        #expect(history.first?.completedSetCount == 1)
        #expect(history.first?.completedExercises.count == 1)
        #expect(history.first?.completedVolumeKilograms == 500)
        #expect(history.totalCompletedVolumeKilograms == 500)
        #expect(relaunched.socialManager.getCurrentStreak() == 1)
    }

    @Test(arguments: [(0, 3), (1, 3), (2, 0), (9, 0)])
    func storedStreakExpiresAfterAMissedCalendarDay(daysAgo: Int, expected: Int) throws {
        let suiteName = "betterfit.tests.stale.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let calendar = Calendar.current
        let lastDay = try #require(
            calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: Date())))
        LocalPersistenceService(userDefaults: defaults).saveStreakDataSynchronously(
            currentStreak: 3, longestStreak: 5, lastWorkoutDate: lastDay)

        let relaunched = BetterFit(
            persistenceService: LocalPersistenceService(userDefaults: defaults))

        #expect(relaunched.socialManager.getCurrentStreak() == expected)
        #expect(relaunched.socialManager.getUserProfile().currentStreak == expected)
        #expect(relaunched.socialManager.getLongestStreak() == 5)
    }

    @Test func asyncPersistenceLoadRestoresWorkoutsStreakAndNotifiesObservers() async throws {
        let savedWorkout = Workout(
            name: "Async Session",
            exercises: [
                WorkoutExercise(
                    exercise: bench,
                    sets: [ExerciseSet(reps: 5, weight: 80, isCompleted: true)]
                )
            ],
            date: Date(),
            duration: 1500,
            isCompleted: true
        )
        let persistence = StubAsyncPersistenceService(
            workouts: [savedWorkout],
            streak: (currentStreak: 3, longestStreak: 7, lastWorkoutDate: savedWorkout.date)
        )

        let (notifications, continuation) = AsyncStream<ObjectIdentifier>.makeStream()
        let token = NotificationCenter.default.addObserver(
            forName: BetterFit.historyDidChangeNotification,
            object: nil,
            queue: nil
        ) { notification in
            guard let source = notification.object as? BetterFit else { return }
            continuation.yield(ObjectIdentifier(source))
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(5))
            continuation.finish()
        }
        defer {
            timeout.cancel()
            NotificationCenter.default.removeObserver(token)
            continuation.finish()
        }

        let betterFit = BetterFit(persistenceService: persistence)
        let received = await notifications.first { $0 == ObjectIdentifier(betterFit) }
        try #require(received != nil, "Timed out waiting for this instance to restore history")

        #expect(betterFit.getWorkoutHistory().map(\.id) == [savedWorkout.id])
        #expect(betterFit.socialManager.getCurrentStreak() == 3)
        #expect(betterFit.socialManager.getLongestStreak() == 7)
    }
}

// MARK: - Stub Async Persistence

private final class StubAsyncPersistenceService: PersistenceProtocol {
    private let workouts: [Workout]
    private let streak: (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?)

    init(
        workouts: [Workout],
        streak: (currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?)
    ) {
        self.workouts = workouts
        self.streak = streak
    }

    func saveWorkout(_ workout: Workout) async throws {}
    func getWorkouts() async throws -> [Workout] { workouts }
    func getWorkouts(from startDate: Date, to endDate: Date) async throws -> [Workout] { workouts }
    func deleteWorkout(_ workoutId: UUID) async throws {}
    func saveTemplate(_ template: WorkoutTemplate) async throws {}
    func getTemplates() async throws -> [WorkoutTemplate] { [] }
    func deleteTemplate(_ templateId: UUID) async throws {}
    func savePlan(_ plan: TrainingPlan) async throws {}
    func getActivePlan() async throws -> TrainingPlan? { nil }
    func getPlans() async throws -> [TrainingPlan] { [] }
    func deletePlan(_ planId: UUID) async throws {}
    func saveUserProfile(_ profile: UserProfile) async throws {}
    func getUserProfile() async throws -> UserProfile? { nil }
    func saveBodyMapRecovery(_ recovery: BodyMapRecovery) async throws {}
    func getBodyMapRecovery() async throws -> BodyMapRecovery? { nil }
    func saveStreakData(currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?) async throws {}
    func getStreakData() async throws -> (
        currentStreak: Int, longestStreak: Int, lastWorkoutDate: Date?
    ) {
        streak
    }
    func clearAllData() async throws {}
}
