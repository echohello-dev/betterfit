import Foundation
import Testing

@testable import BetterFit

/// Finishing a workout only earns credit for performed work:
/// zero-set set-based sessions keep their history record without training credit,
/// partial sessions credit only logged work, and non-set modalities stay protected.
struct UnloggedFinishTests {
    private func exercise(_ name: String, _ group: MuscleGroup, logged: Bool) -> WorkoutExercise {
        WorkoutExercise(
            exercise: Exercise(name: name, equipmentRequired: .barbell, muscleGroups: [group]),
            sets: [ExerciseSet(reps: 8, weight: 60, isCompleted: logged)]
        )
    }

    @Test func finishingWithNoLoggedSetsKeepsTheRecordButGivesNoCredit() throws {
        let suiteName = "betterfit.tests.unlogged.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))

        betterFit.completeWorkout(
            Workout(
                name: "Untouched",
                exercises: [exercise("Bench Press", .chest, logged: false)],
                duration: 120,
                isCompleted: true
            ),
            saveToHealthKit: false
        )

        let relaunched = BetterFit(
            persistenceService: LocalPersistenceService(userDefaults: defaults))
        for instance in [betterFit, relaunched] {
            #expect(instance.getWorkoutHistory().map(\.name) == ["Untouched"])
            #expect(instance.socialManager.getCurrentStreak() == 0)
            #expect(instance.socialManager.getUserProfile().totalWorkouts == 0)
            #expect(instance.socialManager.getLastWorkoutDate() == nil)
        }
        #expect(betterFit.bodyMapManager.getRecoveryStatus(for: .chest) == .recovered)
    }

    @Test func fallbackStreakRestoreIgnoresZeroSetSessionsAndAllowsLaterSameDayStreak() throws {
        let suiteName = "betterfit.tests.fallback.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let persistence = LocalPersistenceService(userDefaults: defaults)
        let now = Date()

        // Seed only a persisted zero-set strength workout with no stored streak metadata.
        try persistence.saveWorkoutSynchronously(
            Workout(
                name: "Untouched",
                exercises: [exercise("Bench Press", .chest, logged: false)],
                date: now,
                duration: 90,
                isCompleted: true
            )
        )

        let relaunched = BetterFit(persistenceService: persistence)
        #expect(relaunched.getWorkoutHistory().map(\.name) == ["Untouched"])
        #expect(relaunched.socialManager.getCurrentStreak() == 0)
        #expect(relaunched.socialManager.getLastWorkoutDate() == nil)

        // Completing a real logged session later the same day must still start the streak.
        relaunched.completeWorkout(
            Workout(
                name: "Real Push",
                exercises: [exercise("Bench Press", .chest, logged: true)],
                date: now.addingTimeInterval(600),
                duration: 1800,
                isCompleted: true
            ),
            saveToHealthKit: false
        )
        #expect(relaunched.socialManager.getCurrentStreak() == 1)
        #expect(relaunched.socialManager.getUserProfile().totalWorkouts == 1)
    }

    @Test func partialFinishCreditsRecoveryOnlyForLoggedExercises() throws {
        let suiteName = "betterfit.tests.partial.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))

        let partial = Workout(
            name: "Partial",
            exercises: [
                exercise("Bench Press", .chest, logged: true),
                exercise("Back Squat", .quads, logged: false)
            ],
            duration: 900,
            isCompleted: true
        )

        var map = BodyMapRecovery()
        map.recordWorkout(partial)
        #expect(map.regions[.chest] == .fatigued)
        #expect(map.regions[.legs] == nil)

        betterFit.completeWorkout(partial, saveToHealthKit: false)
        #expect(betterFit.bodyMapManager.getRecoveryStatus(for: .chest) == .fatigued)
        #expect(betterFit.bodyMapManager.getRecoveryStatus(for: .legs) == .recovered)
        #expect(betterFit.socialManager.getCurrentStreak() == 1)
        #expect(betterFit.socialManager.getUserProfile().totalWorkouts == 1)
    }

    @Test func zeroSetSessionDoesNotAdaptActivePlan() throws {
        let suiteName = "betterfit.tests.adapt.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))

        let plan = TrainingPlan(name: "Strength", goal: .strength)
        betterFit.planManager.addPlan(plan)
        betterFit.planManager.setActivePlan(plan.id)

        betterFit.completeWorkout(
            Workout(
                name: "Untouched",
                exercises: [exercise("Bench Press", .chest, logged: false)],
                duration: 60,
                isCompleted: true
            ),
            saveToHealthKit: false
        )
        #expect(betterFit.planManager.getActivePlan()?.aiAdapted == false)
    }

    @Test func nonSetDurationSessionStillEarnsFullTrainingCredit() throws {
        let suiteName = "betterfit.tests.nonset.duration.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        let now = Date()

        let run = Workout(
            name: "Morning Run",
            exercises: [],
            date: now,
            duration: 1800,
            isCompleted: true
        )

        #expect(!run.isSetBasedSession)
        #expect(run.earnsTrainingCredit)
        #expect(run.creditedExercises.isEmpty)

        betterFit.completeWorkout(run, saveToHealthKit: false)

        let relaunched = BetterFit(
            persistenceService: LocalPersistenceService(userDefaults: defaults))
        for instance in [betterFit, relaunched] {
            #expect(instance.getWorkoutHistory().map(\.name) == ["Morning Run"])
            #expect(instance.socialManager.getCurrentStreak() == 1)
            #expect(instance.socialManager.getUserProfile().totalWorkouts == 1)
        }

        let summary = WorkoutHistorySummary(workouts: [run], now: now)
        #expect(summary.streak == 1)
        #expect(summary.weekCount == 1)
        #expect(summary.recent.map(\.name) == ["Morning Run"])
    }

    @Test func nonSetExerciseSessionPreservesRecoveryAndRecommendations() throws {
        let suiteName = "betterfit.tests.nonset.exercise.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        let now = Date()

        let hipFlow = Exercise(
            name: "Hip Mobility Flow", equipmentRequired: .bodyweight, muscleGroups: [.quads, .glutes]
        )
        let squat = Exercise(
            name: "Bodyweight Squat", equipmentRequired: .bodyweight, muscleGroups: [.quads]
        )
        let pushup = Exercise(
            name: "Push-up", equipmentRequired: .bodyweight, muscleGroups: [.chest]
        )

        let mobility = Workout(
            name: "Mobility Flow",
            exercises: [WorkoutExercise(exercise: hipFlow, sets: [])],
            date: now, duration: 900, isCompleted: true
        )
        #expect(!mobility.isSetBasedSession)
        #expect(mobility.earnsTrainingCredit)
        #expect(mobility.creditedExercises.map(\.exercise.name) == ["Hip Mobility Flow"])

        betterFit.completeWorkout(mobility, saveToHealthKit: false)
        #expect(betterFit.bodyMapManager.getRecoveryStatus(for: .legs) == .fatigued)
        #expect(betterFit.socialManager.getCurrentStreak() == 1)

        // Recovery recommendation should still respect the non-set session's worked region.
        let template = WorkoutTemplate(
            name: "Planned",
            exercises: [TemplateExercise(exercise: squat, targetSets: [TargetSet(reps: 10)])]
        )
        betterFit.templateManager.addTemplate(template)
        let plan = TrainingPlan(
            name: "Plan",
            weeks: [TrainingWeek(weekNumber: 1, workouts: [template.id])],
            goal: .generalFitness
        )
        betterFit.planManager.addPlan(plan)
        betterFit.planManager.setActivePlan(plan.id)
        betterFit.equipmentSwapManager.setAvailableEquipment([.bodyweight])

        let recommended = betterFit.getRecommendedWorkout(
            from: [pushup], avoidingRegionsTrainedSince: now.addingTimeInterval(-3600), asOf: now
        )
        #expect(recommended?.exercises.map(\.exercise) == [pushup])
    }

    @Test func emptyQuickWorkoutKeepsRecordButEarnsNoCreditThroughRelaunch() throws {
        let suiteName = "betterfit.tests.quick.empty.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        let now = Date()

        let emptyQuick = Workout(
            name: "Quick workout",
            exercises: [],
            date: now,
            duration: 95,
            isCompleted: true,
            tracksSets: true
        )
        #expect(emptyQuick.isSetBasedSession)
        #expect(!emptyQuick.earnsTrainingCredit)

        betterFit.completeWorkout(emptyQuick, saveToHealthKit: false)

        let relaunched = BetterFit(
            persistenceService: LocalPersistenceService(userDefaults: defaults))
        for instance in [betterFit, relaunched] {
            let history = instance.getWorkoutHistory()
            #expect(history.map(\.name) == ["Quick workout"])
            #expect(history.first?.tracksSets == true)
            #expect(history.first?.earnsTrainingCredit == false)
            #expect(instance.socialManager.getCurrentStreak() == 0)
            #expect(instance.socialManager.getUserProfile().totalWorkouts == 0)
            #expect(instance.socialManager.getLastWorkoutDate() == nil)
        }

        let summary = WorkoutHistorySummary(workouts: relaunched.getWorkoutHistory(), now: now)
        #expect(summary.streak == 0)
        #expect(summary.weekCount == 0)
        #expect(summary.recent.map(\.name) == ["Quick workout"])
    }

    @Test func quickWorkoutWithLoggedSetEarnsCredit() {
        let loggedQuick = Workout(
            name: "Quick workout",
            exercises: [exercise("Bench Press", .chest, logged: true)],
            duration: 600,
            isCompleted: true,
            tracksSets: true
        )
        #expect(loggedQuick.isSetBasedSession)
        #expect(loggedQuick.earnsTrainingCredit)
        #expect(loggedQuick.creditedExercises.map(\.exercise.name) == ["Bench Press"])
    }

    @Test func legacyCompletedNonSetRecordEarnsCreditWhileBlankStubDoesNot() {
        let legacyRun = Workout(name: "Legacy Cardio", exercises: [], duration: nil, isCompleted: true)
        let blankStub = Workout(name: "Blank Draft", exercises: [], duration: nil, isCompleted: false)

        #expect(legacyRun.earnsTrainingCredit)
        #expect(!blankStub.earnsTrainingCredit)
    }

    @Test func historySummaryLeavesUnloggedSessionsOutOfStreakAndWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        let twoDaysAgo = try #require(calendar.date(byAdding: .day, value: -2, to: now))

        let summary = WorkoutHistorySummary(
            workouts: [
                Workout(
                    name: "Untouched",
                    exercises: [exercise("Bench Press", .chest, logged: false)],
                    date: now,
                    isCompleted: true
                ),
                Workout(
                    name: "Morning Run",
                    exercises: [],
                    date: yesterday,
                    duration: 1800,
                    isCompleted: true
                ),
                Workout(
                    name: "Partial Push",
                    exercises: [
                        exercise("Bench Press", .chest, logged: true),
                        exercise("Back Squat", .quads, logged: false)
                    ],
                    date: twoDaysAgo,
                    duration: 1200,
                    isCompleted: true
                )
            ],
            now: now,
            calendar: calendar
        )

        #expect(summary.streak == 2)
        #expect(summary.weekCount == 2)
        #expect(summary.recent.map(\.name) == ["Untouched", "Morning Run", "Partial Push"])
    }
}

extension UnloggedFinishTests {
    @Test(arguments: [false, true])
    func staleSnapshotCannotReopenCredit(relaunchBeforeRetry: Bool) throws {
        let suite = "betterfit.tests.stale.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func launch() -> BetterFit {
            BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        }

        var app = launch()
        let stale = Workout(
            name: "Bench", exercises: [exercise("Bench press", .chest, logged: false)],
            duration: 90, isCompleted: true
        )
        var logged = stale
        logged.exercises[0].sets[0].isCompleted = true
        app.completeWorkout(stale, saveToHealthKit: false)
        #expect(logged.completionAction(in: app.getWorkoutHistory()).writesHealthKit)
        app.completeWorkout(logged, saveToHealthKit: false)
        #expect(app.socialManager.getUserProfile().totalWorkouts == 1)
        #expect(app.bodyMapManager.getRecoveryStatus(for: .chest) == .fatigued)

        app.completeWorkout(stale, saveToHealthKit: false)
        if relaunchBeforeRetry { app = launch() }
        let history = app.getWorkoutHistory()
        #expect(history.map(\.id) == [logged.id])
        #expect(history.first?.completedSetCount == 1)
        #expect(!stale.completionAction(in: history).writesHealthKit)
        #expect(!logged.completionAction(in: history).writesHealthKit)
        let recovery = app.bodyMapManager.getRecoveryMap()
        app.completeWorkout(logged, saveToHealthKit: false)
        #expect(app.bodyMapManager.getRecoveryMap().regions == recovery.regions)
        for instance in [app, launch()] {
            #expect(instance.socialManager.getUserProfile().totalWorkouts == 1)
            #expect(instance.getWorkoutHistory().map(\.completedSetCount) == [1])
            #expect(WeeklyTargetsSummary(workouts: instance.getWorkoutHistory()).workoutsDone == 1)
        }
    }
}
