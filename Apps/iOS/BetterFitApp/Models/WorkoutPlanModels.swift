import BetterFit
import Foundation
import SwiftUI

// MARK: - Workout Plan Day

/// Represents a single day in the workout plan
struct WorkoutPlanDay: Identifiable, Equatable {
    let id: UUID
    let date: Date
    var name: String?
    var workoutType: WorkoutType?
    var exercises: [PlannedExercise]
    var targetDurationMinutes: Int?
    var isRest: Bool

    var isScheduledRest: Bool { isRest || (exercises.isEmpty && workoutType == nil) }
    var isCompleted: Bool

    init(
        id: UUID = UUID(),
        date: Date,
        workoutType: WorkoutType? = nil,
        name: String? = nil,
        exercises: [PlannedExercise] = [],
        targetDurationMinutes: Int? = nil,
        isRest: Bool = false,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.date = date
        self.name = name
        self.workoutType = workoutType
        self.exercises = exercises
        self.targetDurationMinutes = targetDurationMinutes
        self.isRest = isRest
        self.isCompleted = isCompleted
    }

    // Custom Equatable to compare by id only (avoid PlannedExercise array issues)
    static func == (lhs: WorkoutPlanDay, rhs: WorkoutPlanDay) -> Bool {
        lhs.id == rhs.id
    }

    var dayOfWeek: String {
        date.formatted(.dateTime.weekday(.abbreviated))
    }

    var fullDayName: String {
        date.formatted(.dateTime.weekday(.wide))
    }

    var dayNumber: Int {
        Calendar.current.component(.day, from: date)
    }

    var isToday: Bool {
        Calendar.current.isDateInToday(date)
    }

    /// Convert the plan day to a Workout for starting/executing
    func toWorkout() -> Workout {
        let workoutName = name ?? workoutType.map { "\($0.rawValue) Day" } ?? "Today's workout"
        let workoutExercises = exercises.map { $0.toWorkoutExercise() }
        return Workout(
            name: workoutName,
            exercises: workoutExercises,
            date: date,
            duration: targetDurationMinutes.map { TimeInterval($0 * 60) }
        )
    }
}

// MARK: - Workout Type

enum WorkoutType: String, CaseIterable, Equatable {
    case push = "Push"
    case pull = "Pull"
    case legs = "Legs"
    case upper = "Upper"
    case lower = "Lower"
    case fullBody = "Full Body"
    case cardio = "Cardio"
    case rest = "Rest"

    var icon: String {
        switch self {
        case .push: return "arrow.up.circle.fill"
        case .pull: return "arrow.down.circle.fill"
        case .legs: return "figure.walk"
        case .upper: return "figure.arms.open"
        case .lower: return "figure.run"
        case .fullBody: return "figure.strengthtraining.traditional"
        case .cardio: return "heart.fill"
        case .rest: return "moon.fill"
        }
    }

    var primaryCategory: ExerciseCategory {
        switch self {
        case .push: return .push
        case .pull: return .pull
        case .legs: return .legs
        case .upper: return .push
        case .lower: return .legs
        case .fullBody: return .compound
        case .cardio: return .cardio
        case .rest: return .all
        }
    }
}

// MARK: - Workout Plan Manager

/// Manages the workout plan for multiple weeks
@Observable
final class WorkoutPlanManager {
    private(set) var planDays: [Date: WorkoutPlanDay] = [:]
    private let calendar = Calendar.current
    private let trainingSetup: TrainingSetup?
    private var equipment: Set<Equipment>
    private var editedDates: Set<Date> = []
    var usesTrainingSetup: Bool { trainingSetup != nil }
    var configuredDurationMinutes: Int? { trainingSetup?.workoutDurationMinutes }

    // Push/Pull/Legs split pattern
    private let splitPattern: [WorkoutType?] = [.push, nil, .pull, .legs, nil, .upper, nil]

    init(
        trainingSetup: TrainingSetup? = nil,
        equipment: Set<Equipment> = GymProfileStore().load().availableEquipment
    ) {
        self.trainingSetup = trainingSetup
        self.equipment = equipment
        generateInitialPlan()
    }

    // MARK: - Plan Generation

    /// Generate a 4-week workout plan starting from today
    private func generateInitialPlan() {
        let today = calendar.startOfDay(for: Date.now)
        let planStart = calendar.startOfDay(for: trainingSetup?.startDate ?? today)

        // Generate 4 weeks (28 days) of workouts
        for dayOffset in 0..<28 {
            guard let date = calendar.date(byAdding: .day, value: dayOffset, to: today) else {
                continue
            }

            let weekdayIndex = (calendar.component(.weekday, from: date) + 5) % 7  // Mon=0, Sun=6
            let trainingDay = calendar.dateComponents([.day], from: planStart, to: date).day ?? 0
            let workoutType = if let trainingSetup {
                trainingSetup.workoutType(onDayOffset: trainingDay)
            } else {
                splitPattern[weekdayIndex]
            }
            let isRest = workoutType == nil
            let exercises = workoutType.map { self.exercises(for: $0) } ?? []

            planDays[date] = WorkoutPlanDay(
                date: date,
                workoutType: workoutType,
                exercises: exercises,
                targetDurationMinutes: isRest ? nil : trainingSetup?.workoutDurationMinutes,
                isRest: isRest
            )
        }
    }

    func updateEquipment(_ equipment: Set<Equipment>) {
        guard self.equipment != equipment else { return }
        self.equipment = equipment
        guard usesTrainingSetup else { return }

        for (date, day) in planDays where !editedDates.contains(date) && !day.isCompleted {
            guard let workoutType = day.workoutType, !day.isRest else { continue }
            planDays[date]?.exercises = exercises(for: workoutType)
        }
    }

    /// Get the plan day for a specific date
    func getPlanDay(for date: Date) -> WorkoutPlanDay? {
        let startOfDay = calendar.startOfDay(for: date)
        return planDays[startOfDay]
    }

    /// Get today's plan day
    func getTodayPlan() -> WorkoutPlanDay? {
        getPlanDay(for: Date.now)
    }

    /// Get the current week's plan days
    func getCurrentWeekDays() -> [WorkoutPlanDay] {
        let today = calendar.startOfDay(for: Date.now)
        let weekday = calendar.component(.weekday, from: today)
        let daysFromMonday = (weekday + 5) % 7

        guard let monday = calendar.date(byAdding: .day, value: -daysFromMonday, to: today) else {
            return []
        }

        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: monday) else {
                return nil
            }
            return planDays[date] ?? WorkoutPlanDay(date: date, isRest: true)
        }
    }

    /// Get plan days for a date range
    func getPlanDays(from startDate: Date, to endDate: Date) -> [WorkoutPlanDay] {
        var days: [WorkoutPlanDay] = []
        var currentDate = calendar.startOfDay(for: startDate)
        let end = calendar.startOfDay(for: endDate)

        while currentDate <= end {
            if let planDay = planDays[currentDate] {
                days.append(planDay)
            } else {
                days.append(WorkoutPlanDay(date: currentDate, isRest: true))
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: currentDate) else { break }
            currentDate = next
        }

        return days
    }

    // MARK: - Exercise Management

    /// Update exercises for a specific date
    func updateExercises(for date: Date, exercises: [PlannedExercise]) {
        let startOfDay = calendar.startOfDay(for: date)
        editedDates.insert(startOfDay)
        if var planDay = planDays[startOfDay] {
            planDay.exercises = exercises
            planDay.isRest = exercises.isEmpty
            planDay.targetDurationMinutes = dayDuration(
                current: planDay.targetDurationMinutes, isRest: planDay.isRest)
            planDays[startOfDay] = planDay
        } else {
            planDays[startOfDay] = WorkoutPlanDay(
                date: startOfDay,
                workoutType: .fullBody,
                exercises: exercises,
                targetDurationMinutes: dayDuration(isRest: exercises.isEmpty),
                isRest: exercises.isEmpty
            )
        }
    }

    private func dayDuration(requested: Int? = nil, current: Int? = nil, isRest: Bool) -> Int? {
        TrainingSetupPreferences.dayDurationMinutes(
            requested: requested,
            current: current,
            configured: configuredDurationMinutes,
            isRest: isRest
        )
    }

    /// Replace an entire plan day (type + exercises).
    func replaceDay(_ day: WorkoutPlanDay) {
        let startOfDay = calendar.startOfDay(for: day.date)
        editedDates.insert(startOfDay)
        let existing = planDays[startOfDay]
        let resolvedDuration = dayDuration(
            requested: day.targetDurationMinutes,
            current: existing?.targetDurationMinutes,
            isRest: day.isRest
        )
        // Keep date keyed consistently.
        planDays[startOfDay] = WorkoutPlanDay(
            id: day.id,
            date: startOfDay,
            workoutType: day.workoutType,
            name: day.name,
            exercises: day.exercises,
            targetDurationMinutes: resolvedDuration,
            isRest: day.isRest,
            isCompleted: day.isCompleted
        )
    }

    /// Add exercise to a date
    func addExercise(_ exercise: PlannedExercise, to date: Date) {
        let startOfDay = calendar.startOfDay(for: date)
        editedDates.insert(startOfDay)
        if var planDay = planDays[startOfDay] {
            planDay.exercises.append(exercise)
            planDay.isRest = false
            planDay.targetDurationMinutes = dayDuration(
                current: planDay.targetDurationMinutes, isRest: false)
            planDays[startOfDay] = planDay
        } else {
            // Create a new plan day if one doesn't exist
            let newDay = WorkoutPlanDay(
                date: startOfDay,
                workoutType: .fullBody,
                exercises: [exercise],
                targetDurationMinutes: dayDuration(isRest: false),
                isRest: false
            )
            planDays[startOfDay] = newDay
        }
    }

    /// Add exercise to today's plan
    func addExerciseToToday(_ exercise: PlannedExercise) {
        addExercise(exercise, to: Date.now)
    }

    /// Remove exercise from a date
    func removeExercise(at index: Int, from date: Date) {
        let startOfDay = calendar.startOfDay(for: date)
        if var planDay = planDays[startOfDay], planDay.exercises.indices.contains(index) {
            editedDates.insert(startOfDay)
            planDay.exercises.remove(at: index)
            planDay.isRest = planDay.exercises.isEmpty
            planDay.targetDurationMinutes = dayDuration(
                current: planDay.targetDurationMinutes, isRest: planDay.isRest)
            planDays[startOfDay] = planDay
        }
    }

    /// Replace exercise at index
    func replaceExercise(at index: Int, with exercise: PlannedExercise, on date: Date) {
        let startOfDay = calendar.startOfDay(for: date)
        if var planDay = planDays[startOfDay], planDay.exercises.indices.contains(index) {
            editedDates.insert(startOfDay)
            planDay.exercises[index] = exercise
            planDays[startOfDay] = planDay
        }
    }

    /// Move exercise from one index to another
    func moveExercise(from source: IndexSet, to destination: Int, on date: Date) {
        let startOfDay = calendar.startOfDay(for: date)
        if var planDay = planDays[startOfDay] {
            editedDates.insert(startOfDay)
            planDay.exercises.move(fromOffsets: source, toOffset: destination)
            planDays[startOfDay] = planDay
        }
    }

    /// Mark a day as completed
    func markDayCompleted(_ date: Date) {
        let startOfDay = calendar.startOfDay(for: date)
        if var planDay = planDays[startOfDay], !planDay.isScheduledRest {
            planDay.isCompleted = true
            planDays[startOfDay] = planDay
        }
    }

    // MARK: - Exercise Generation

    func exercises(for type: WorkoutType) -> [PlannedExercise] {
        trainingSetup?.exercises(for: type, equipment: equipment) ?? generateExercises(for: type)
    }

    private func generateExercises(for workoutType: WorkoutType) -> [PlannedExercise] {
        switch workoutType {
        case .push:
            return [
                PlannedExercise(
                    name: "Bench Press", category: .push, sets: 4, reps: "8",
                    targetWeight: "135 lbs", muscleGroups: ["Chest", "Triceps"]),
                PlannedExercise(
                    name: "Overhead Press", category: .push, sets: 3, reps: "8",
                    targetWeight: "95 lbs", muscleGroups: ["Shoulders", "Triceps"]),
                PlannedExercise(
                    name: "Incline Dumbbell Press", category: .push, sets: 3, reps: "10",
                    targetWeight: "50 lbs", muscleGroups: ["Upper Chest"], equipmentRequired: .dumbbell),
                PlannedExercise(
                    name: "Tricep Pushdowns", category: .push, sets: 3, reps: "12",
                    targetWeight: "40 lbs", muscleGroups: ["Triceps"], equipmentRequired: .cable),
            ]
        case .pull:
            return [
                PlannedExercise(
                    name: "Deadlift", category: .pull, sets: 4, reps: "5", targetWeight: "225 lbs",
                    muscleGroups: ["Back", "Hamstrings", "Glutes"]),
                PlannedExercise(
                    name: "Pull-ups", category: .pull, sets: 4, reps: "8",
                    muscleGroups: ["Lats", "Biceps"], equipmentRequired: .bodyweight),
                PlannedExercise(
                    name: "Barbell Row", category: .pull, sets: 3, reps: "8",
                    targetWeight: "135 lbs", muscleGroups: ["Back", "Biceps"]),
                PlannedExercise(
                    name: "Face Pulls", category: .pull, sets: 3, reps: "15",
                    targetWeight: "30 lbs", muscleGroups: ["Rear Delts", "Traps"], equipmentRequired: .cable),
            ]
        case .legs:
            return [
                PlannedExercise(
                    name: "Squat", category: .legs, sets: 4, reps: "6", targetWeight: "185 lbs",
                    muscleGroups: ["Quads", "Glutes"]),
                PlannedExercise(
                    name: "Romanian Deadlift", category: .legs, sets: 3, reps: "10",
                    targetWeight: "135 lbs", muscleGroups: ["Hamstrings", "Glutes"]),
                PlannedExercise(
                    name: "Leg Press", category: .legs, sets: 3, reps: "12",
                    targetWeight: "270 lbs", muscleGroups: ["Quads"], equipmentRequired: .machine),
                PlannedExercise(
                    name: "Calf Raises", category: .legs, sets: 4, reps: "15",
                    targetWeight: "100 lbs", muscleGroups: ["Calves"], equipmentRequired: .machine),
            ]
        case .upper:
            return [
                PlannedExercise(
                    name: "Bench Press", category: .push, sets: 3, reps: "8",
                    targetWeight: "135 lbs", muscleGroups: ["Chest"]),
                PlannedExercise(
                    name: "Barbell Row", category: .pull, sets: 3, reps: "8",
                    targetWeight: "135 lbs", muscleGroups: ["Back"]),
                PlannedExercise(
                    name: "Shoulder Press", category: .push, sets: 3, reps: "10",
                    targetWeight: "65 lbs", muscleGroups: ["Shoulders"]),
                PlannedExercise(
                    name: "Lat Pulldown", category: .pull, sets: 3, reps: "10",
                    targetWeight: "100 lbs", muscleGroups: ["Lats"], equipmentRequired: .cable),
            ]
        case .lower:
            return [
                PlannedExercise(
                    name: "Squat", category: .legs, sets: 4, reps: "6", targetWeight: "185 lbs",
                    muscleGroups: ["Quads", "Glutes"]),
                PlannedExercise(
                    name: "Leg Curl", category: .legs, sets: 3, reps: "12",
                    targetWeight: "80 lbs", muscleGroups: ["Hamstrings"], equipmentRequired: .machine),
                PlannedExercise(
                    name: "Hip Thrust", category: .legs, sets: 3, reps: "10",
                    targetWeight: "135 lbs", muscleGroups: ["Glutes"]),
                PlannedExercise(
                    name: "Calf Raises", category: .legs, sets: 3, reps: "15",
                    targetWeight: "100 lbs", muscleGroups: ["Calves"], equipmentRequired: .machine),
            ]
        case .fullBody:
            return [
                PlannedExercise(
                    name: "Squat", category: .legs, sets: 3, reps: "8", targetWeight: "155 lbs",
                    muscleGroups: ["Quads", "Glutes"]),
                PlannedExercise(
                    name: "Bench Press", category: .push, sets: 3, reps: "8",
                    targetWeight: "135 lbs", muscleGroups: ["Chest"]),
                PlannedExercise(
                    name: "Barbell Row", category: .pull, sets: 3, reps: "8",
                    targetWeight: "115 lbs", muscleGroups: ["Back"]),
                PlannedExercise(
                    name: "Overhead Press", category: .push, sets: 3, reps: "8",
                    targetWeight: "85 lbs", muscleGroups: ["Shoulders"]),
            ]
        case .cardio:
            return [
                PlannedExercise(
                    name: "Treadmill Run", category: .cardio, sets: 1, reps: "30 min",
                    muscleGroups: ["Cardio"], equipmentRequired: .machine)
            ]
        case .rest:
            return []
        }
    }
}

// MARK: - Exercise Category Extension

extension ExerciseCategory {
    var categoryColor: Color {
        switch self {
        case .push: return .blue
        case .pull: return .purple
        case .legs: return .orange
        case .core: return .yellow
        case .cardio: return .red
        case .compound: return .green
        case .all: return .gray
        }
    }
}
