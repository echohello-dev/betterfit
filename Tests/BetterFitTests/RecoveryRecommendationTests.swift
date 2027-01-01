import Foundation
import Testing
import BetterFit

struct RecoveryRecommendationTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let curl = Exercise(name: "Curl", equipmentRequired: .dumbbell, muscleGroups: [.biceps])
    private let extensionExercise = Exercise(
        name: "Triceps Extension", equipmentRequired: .dumbbell, muscleGroups: [.triceps])
    private let squat = Exercise(
        name: "Squat", equipmentRequired: .bodyweight, muscleGroups: [.quads, .glutes])

    // MARK: - Adaptation

    @Test func replacesRepeatedEntriesByRegionAndPreservesTargetsAndStoredData() throws {
        let template = WorkoutTemplate(name: "Training", exercises: [
            TemplateExercise(exercise: extensionExercise, targetSets: [TargetSet(reps: 8, weight: 12)]),
            TemplateExercise(exercise: squat, targetSets: [TargetSet(reps: 10)]),
            TemplateExercise(exercise: extensionExercise, targetSets: [
                TargetSet(reps: 6, weight: 14), TargetSet(reps: 5, weight: 16)
            ])
        ])
        let betterFit = try makeBetterFit(template: template)
        record(curl, at: date.addingTimeInterval(-3600), in: betterFit)
        let plan = betterFit.planManager.getActivePlan()
        let history = betterFit.getWorkoutHistory()
        let recovery = betterFit.bodyMapManager.getRecoveryStatus(for: .arms)

        let workout = try #require(recommend(betterFit, catalogue: [curl, extensionExercise, squat]))

        #expect(workout.exercises.map(\.exercise) == [squat, squat, squat])
        #expect(Set(workout.exercises.map(\.id)).count == 3)
        #expect(workout.exercises.map { $0.sets.map(\.reps) } == [[8], [10], [6, 5]])
        #expect(workout.exercises.map { $0.sets.map(\.weight) } == [[12], [nil], [14, 16]])
        #expect(workout.exercises.flatMap(\.sets).allSatisfy { !$0.isCompleted })
        #expect(workout.name == template.name)
        #expect(workout.templateId == template.id)
        #expect(!workout.isCompleted)
        #expect(betterFit.templateManager.getTemplate(id: template.id) == template)
        #expect(betterFit.planManager.getActivePlan() == plan)
        #expect(betterFit.getWorkoutHistory() == history)
        #expect(betterFit.bodyMapManager.getRecoveryStatus(for: .arms) == recovery)
        #expect(betterFit.getRecommendedWorkout(from: [squat])?.exercises.first?.exercise == extensionExercise)
        #expect(betterFit.getRecommendedWorkout()?.exercises.first?.exercise == extensionExercise)
    }

    @Test func skipsUnavailableUnknownAndPartlyFatiguedAlternativesInCatalogueOrder() throws {
        let betterFit = try makeBetterFit()
        record(curl, at: date, in: betterFit)
        let unavailable = Exercise(name: "Leg Press", equipmentRequired: .machine, muscleGroups: [.quads])
        let unknown = Exercise(name: "Unknown", equipmentRequired: .bodyweight, muscleGroups: [])
        let mixed = Exercise(
            name: "Mixed", equipmentRequired: .bodyweight, muscleGroups: [.glutes, .forearms])
        let crunch = Exercise(name: "Crunch", equipmentRequired: .bodyweight, muscleGroups: [.abs])

        let workout = try #require(recommend(
            betterFit, catalogue: [unavailable, unknown, mixed, squat, crunch]))
        #expect(workout.exercises.map(\.exercise) == [squat])

        betterFit.equipmentSwapManager.setAvailableEquipment([.machine])
        #expect(recommend(betterFit, catalogue: [unavailable, squat])?.exercises.first?.exercise == unavailable)
    }

    @Test(arguments: ["empty catalogue", "trained region", "unavailable equipment", "unknown muscles"])
    func retainsEntryWhenNoEligibleAlternativeExists(_ scenario: String) throws {
        let betterFit = try makeBetterFit()
        record(curl, at: date, in: betterFit)
        let catalogue: [Exercise]
        switch scenario {
        case "trained region": catalogue = [curl]
        case "unavailable equipment":
            catalogue = [Exercise(name: "Leg Press", equipmentRequired: .machine, muscleGroups: [.quads])]
        case "unknown muscles":
            catalogue = [Exercise(name: "Unknown", equipmentRequired: .bodyweight, muscleGroups: [])]
        default: catalogue = []
        }

        let workout = try #require(recommend(betterFit, catalogue: catalogue))
        #expect(workout.exercises.map(\.exercise) == [extensionExercise])
    }

    // MARK: - History Window and Equipment Compatibility

    @Test(arguments: [-86_401.0, -86_400, 0, 1])
    func usesInclusiveWindowAndIgnoresOldAndFutureHistory(_ offset: Double) throws {
        let betterFit = try makeBetterFit()
        record(curl, at: date.addingTimeInterval(offset), in: betterFit)

        let workout = try #require(recommend(betterFit, catalogue: [squat]))
        let isRecent = offset >= -86_400 && offset <= 0
        #expect(workout.exercises.map(\.exercise) == [isRecent ? squat : extensionExercise])
    }

    @Test func noHistoryKeepsEquipmentSwapsAndInvalidWindowDisablesRecoveryAdaptation() throws {
        let barbellCurl = Exercise(name: "Barbell Curl", equipmentRequired: .barbell, muscleGroups: [.biceps])
        let template = WorkoutTemplate(name: "Arms", exercises: [TemplateExercise(exercise: barbellCurl)])
        let betterFit = try makeBetterFit(template: template)

        #expect(recommend(betterFit, catalogue: [curl, squat])?.exercises.first?.exercise == curl)
        record(curl, at: date, in: betterFit)
        #expect(recommend(betterFit, catalogue: [curl, squat])?.exercises.first?.exercise == squat)
        #expect(betterFit.getRecommendedWorkout(
            from: [curl, squat], avoidingRegionsTrainedSince: date.addingTimeInterval(1), asOf: date
        )?.exercises.first?.exercise == curl)
    }

    @Test func considersEveryRecentRegionAndRetainsEntriesWithUnknownMuscles() throws {
        let unknown = Exercise(name: "Unknown", equipmentRequired: .bodyweight, muscleGroups: [])
        let template = WorkoutTemplate(name: "Mixed", exercises: [
            TemplateExercise(exercise: extensionExercise), TemplateExercise(exercise: unknown)
        ])
        let betterFit = try makeBetterFit(template: template)
        record(squat, at: date, in: betterFit)
        record(curl, at: date.addingTimeInterval(-60), in: betterFit)
        let crunch = Exercise(name: "Crunch", equipmentRequired: .bodyweight, muscleGroups: [.abs])

        #expect(recommend(betterFit, catalogue: [squat, crunch])?.exercises.map(\.exercise) == [crunch, unknown])
    }

    @Test func missingPlanReturnsNilAndEmptyTemplateStaysEmpty() throws {
        let template = WorkoutTemplate(name: "Rest")
        let betterFit = try makeBetterFit(template: template)
        record(curl, at: date, in: betterFit)
        #expect(recommend(betterFit, catalogue: [squat])?.exercises.isEmpty == true)
        let plan = try #require(betterFit.planManager.getActivePlan())
        betterFit.planManager.removePlan(plan.id)
        #expect(recommend(betterFit, catalogue: [squat]) == nil)
    }

    @Test func unloggedExercisesDoNotCountAsRecentlyTrained() throws {
        let betterFit = try makeBetterFit()
        betterFit.completeWorkout(Workout(
            name: "Untouched", exercises: [WorkoutExercise(exercise: curl, sets: [ExerciseSet(reps: 8)])],
            date: date, isCompleted: true
        ), saveToHealthKit: false)

        #expect(recommend(betterFit, catalogue: [squat])?.exercises.map(\.exercise) == [extensionExercise])
    }

    // MARK: - Imported Training Duration

    @Test func comparesExportedDurationAcrossDaylightSavingAndUsesRequestedRecovery() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        calendar.firstWeekday = 1
        let formatter = ISO8601DateFormatter()
        let evaluation = try #require(formatter.date(from: "2026-03-15T07:10:00Z"))
        let previousWeekStart = try #require(formatter.date(from: "2026-03-08T08:00:00Z"))
        let export = try HealthExportParser.parseExport(xml: """
            <HealthData>
              <Workout workoutActivityType="Running" duration="90" durationUnit="min"
                       startDate="2026-03-07 10:00:00 -0800"/>
              <Workout workoutActivityType="Running" duration="30" durationUnit="min"
                       startDate="2026-03-08 10:00:00 -0700"/>
              <Workout workoutActivityType="Cycling" duration="45" durationUnit="min"
                       startDate="2026-03-15 00:00:00 -0700"/>
            </HealthData>
            """)
        let betterFit = try makeBetterFit()
        record(curl, at: evaluation, in: betterFit)
        let result = try #require(betterFit.getRecommendedWorkout(
            from: [squat], weeklySummaries: export.weeklyTrainingSummaries(calendar: calendar),
            weeklyTargetSeconds: 1800, calendar: calendar, asOf: evaluation,
            avoidingRegionsTrainedSince: evaluation
        ))
        let comparison = try #require(result.trainingDuration)

        #expect(result.workout.exercises.map(\.exercise) == [squat])
        #expect(comparison.weekStart == previousWeekStart)
        #expect(comparison.recordedSeconds == 1800)
        #expect(comparison.targetSeconds == 1800)
        #expect(comparison.metTarget)
    }

    @Test(arguments: [nil, 0, -1, .infinity, .nan] as [Double?])
    func keepsMeasuredZeroAndOmitsInvalidOrMissingDuration(_ duration: Double?) throws {
        let betterFit = try makeBetterFit()
        let calendar = Calendar(identifier: .iso8601)
        let previousWeek = try #require(calendar.date(byAdding: .weekOfYear, value: -1, to: date))
        let weekStart = try #require(calendar.dateInterval(of: .weekOfYear, for: previousWeek)?.start)
        let result = try #require(betterFit.getRecommendedWorkout(
            from: [squat], weeklySummaries: [.init(weekStart: weekStart, totalDuration: duration)],
            weeklyTargetSeconds: 1800, calendar: calendar, asOf: date
        ))

        #expect(result.workout.exercises.map(\.exercise) == [extensionExercise])
        if duration == 0 {
            #expect(result.trainingDuration?.recordedSeconds == 0)
            #expect(result.trainingDuration?.metTarget == false)
        } else {
            #expect(result.trainingDuration == nil)
        }
    }

    @Test(arguments: [0.0, -1, .infinity, .nan])
    func omitsComparisonForInvalidTarget(_ target: Double) throws {
        let betterFit = try makeBetterFit()
        let calendar = Calendar(identifier: .iso8601)
        let previousWeek = try #require(calendar.date(byAdding: .weekOfYear, value: -1, to: date))
        let weekStart = try #require(calendar.dateInterval(of: .weekOfYear, for: previousWeek)?.start)
        let result = try #require(betterFit.getRecommendedWorkout(
            from: [squat], weeklySummaries: [.init(weekStart: weekStart, totalDuration: 1800)],
            weeklyTargetSeconds: target, calendar: calendar, asOf: date
        ))

        #expect(result.workout.exercises.map(\.exercise) == [extensionExercise])
        #expect(result.trainingDuration == nil)
    }

    @Test func skipsOlderSummariesAndRequiresARecommendedWorkout() throws {
        let betterFit = try makeBetterFit()
        let calendar = Calendar(identifier: .iso8601)
        let olderWeek = try #require(calendar.date(byAdding: .weekOfYear, value: -2, to: date))
        let weekStart = try #require(calendar.dateInterval(of: .weekOfYear, for: olderWeek)?.start)
        let summaries = [WeeklyTrainingSummary(weekStart: weekStart, totalDuration: 1800)]
        let result = try #require(betterFit.getRecommendedWorkout(
            from: [], weeklySummaries: summaries, weeklyTargetSeconds: 1800, calendar: calendar, asOf: date
        ))
        #expect(result.trainingDuration == nil)
        let plan = try #require(betterFit.planManager.getActivePlan())
        betterFit.planManager.removePlan(plan.id)
        #expect(betterFit.getRecommendedWorkout(
            from: [], weeklySummaries: summaries, weeklyTargetSeconds: 1800, calendar: calendar, asOf: date
        ) == nil)
    }

    // MARK: - Fixtures

    private func recommend(_ betterFit: BetterFit, catalogue: [Exercise]) -> Workout? {
        betterFit.getRecommendedWorkout(
            from: catalogue, avoidingRegionsTrainedSince: date.addingTimeInterval(-86_400), asOf: date)
    }

    private func record(_ exercise: Exercise, at date: Date, in betterFit: BetterFit) {
        betterFit.completeWorkout(Workout(
            name: "Completed", exercises: [logged(exercise)], date: date, isCompleted: true
        ), saveToHealthKit: false)
    }

    private func logged(_ exercise: Exercise) -> WorkoutExercise {
        WorkoutExercise(exercise: exercise, sets: [ExerciseSet(reps: 8, isCompleted: true)])
    }

    private func makeBetterFit(template: WorkoutTemplate? = nil) throws -> BetterFit {
        let defaults = try #require(UserDefaults(suiteName: "RecoveryRecommendationTests.\(UUID())"))
        let betterFit = BetterFit(persistenceService: LocalPersistenceService(userDefaults: defaults))
        let template = template ?? WorkoutTemplate(name: "Arms", exercises: [
            TemplateExercise(exercise: extensionExercise)
        ])
        betterFit.templateManager.addTemplate(template)
        let plan = TrainingPlan(name: "Training", weeks: [
            TrainingWeek(weekNumber: 1, workouts: [template.id])
        ], goal: .strength)
        betterFit.planManager.addPlan(plan)
        betterFit.planManager.setActivePlan(plan.id)
        betterFit.equipmentSwapManager.setAvailableEquipment([.dumbbell, .bodyweight])
        return betterFit
    }
}
