import SwiftUI
import BetterFit

// MARK: - Workout lifecycle notifications

extension Notification.Name {
    static let workoutStarted = Notification.Name("BetterFit.workoutStarted")
    static let workoutCompleted = Notification.Name("BetterFit.workoutCompleted")
    static let workoutPaused = Notification.Name("BetterFit.workoutPaused")
    static let workoutResumed = Notification.Name("BetterFit.workoutResumed")
}

// MARK: - Plan helpers (Workout tab)

extension WorkoutHomeView {
    func pairSuperset(currentIndex: Int, withIndex nextIndex: Int) {
        guard nextIndex < exercises.count, currentIndex >= 0 else { return }
        BFSupersetStore.shared.link(exercises[currentIndex].id, exercises[nextIndex].id)
    }

    func startPreview(_ preview: WorkoutPreview) {
        replaceWorkoutPreview(preview)
        onStartWorkout()
    }

    func replaceWorkoutPreview(_ preview: WorkoutPreview) {
        exercises = preview.exercises
        sessionName = preview.name
        workoutType = workoutTypeMatching(preview.name)
        persistExercises(targetMinutes: planManager?.configuredDurationMinutes)
    }

    func workoutTypeMatching(_ name: String) -> WorkoutType? {
        let lowered = name.lowercased()
        if lowered.contains("pull") { return .pull }
        if lowered.contains("push") { return .push }
        if lowered.contains("leg") { return .legs }
        if lowered.contains("upper") { return .upper }
        if lowered.contains("lower") { return .lower }
        if lowered.contains("condition") || lowered.contains("cardio") { return .cardio }
        if lowered.contains("full") { return .fullBody }
        return nil
    }

    func showPreview(named name: String) {
        guard let preview = previewForName(name) else { return }
        workoutPreview = preview
    }

    func previewForName(_ name: String) -> WorkoutPreview? {
        if name == sessionName {
            return WorkoutPreview(
                name: sessionName,
                duration: plannedMinutes,
                exercises: exercises
            )
        }
        guard isDemoModeActive else {
            return suggestedSessions.first(where: { $0.name == name })?.preview
                ?? frequentSessions.first(where: { $0.name == name })?.preview
        }
        return WorkoutPreviewLibrary.sampleWorkouts.first(where: { $0.name == name })
            ?? WorkoutPreview(
                name: name,
                duration: 45,
                exercises: WorkoutHomeView.demoExercises(named: name)
            )
    }

    static func demoExercises(named name: String) -> [PlannedExercise] {
        let lowered = name.lowercased()
        if lowered.contains("leg") {
            return WorkoutPreviewLibrary.sampleWorkouts.first(where: { $0.name == "Legs A" })?.exercises ?? []
        }
        if lowered.contains("push") {
            return WorkoutPreviewLibrary.sampleWorkouts.first(where: { $0.name == "Push A" })?.exercises ?? []
        }
        if lowered.contains("condition") {
            return WorkoutPreviewLibrary.sampleWorkouts.first(where: { $0.name == "Conditioning" })?.exercises ?? []
        }
        return WorkoutPreviewLibrary.sampleWorkouts.first(where: { $0.name == "Pull Day" })?.exercises ?? []
    }

    // MARK: - Data

    func loadPlan() {
        if let plan = todayPlan, !plan.isRest, !plan.exercises.isEmpty {
            exercises = plan.exercises
            workoutType = plan.workoutType
            sessionName = plan.name ?? plan.workoutType.map { "\($0.rawValue) Day" } ?? "Today's session"
        } else if let plan = todayPlan, planManager?.usesTrainingSetup == true {
            exercises = []
            workoutType = plan.workoutType
            sessionName = plan.isRest ? "Rest day" : "Today's session"
            return
        } else if isDemoModeActive, exercises.isEmpty {
            // Seed demo plan into the manager so Start workout picks it up in explicit demo mode.
            exercises = Self.demoPullDay
            workoutType = .pull
            sessionName = "Pull Day"
            persistExercises()
        } else if let plan = todayPlan, plan.isRest {
            exercises = []
            workoutType = nil
            sessionName = "Rest day"
        } else if exercises.isEmpty {
            let equipment = gymProfiles.active.equipment
            let fallbackType = workoutType ?? .fullBody
            let compatible = compatibleExercises(for: fallbackType, equipment: equipment)
            exercises = compatible
            workoutType = compatible.isEmpty ? nil : fallbackType
            sessionName = compatible.isEmpty ? "Today's session" : "\(fallbackType.rawValue) Day"
        }

        // Seed demo history once only in explicit demo mode.
        if isDemoModeActive {
            seedLightDemoIfNeeded()
        }
    }

    /// Saves today's session, keeping its length target unless a new one is given.
    func persistExercises(targetMinutes: Int? = nil) {
        guard let manager = planManager else { return }
        let date = Calendar.current.startOfDay(for: Date())
        let existing = manager.getPlanDay(for: date)
        var day = WorkoutPlanDay(
            id: existing?.id ?? UUID(),
            date: date,
            workoutType: workoutType,
            name: sessionName,
            exercises: exercises,
            isRest: exercises.isEmpty,
            isCompleted: existing?.isCompleted ?? false
        )
        day.targetDurationMinutes = exercises.isEmpty
            ? nil
            : targetMinutes ?? existing?.targetDurationMinutes ?? manager.configuredDurationMinutes
        manager.replaceDay(day)
    }

    func remove(_ exercise: PlannedExercise) {
        exercises.removeAll { $0.id == exercise.id }
        BFSupersetStore.shared.unlink(exercise.id)
        persistExercises()
    }

    func moveExercise(from index: Int, to destination: Int) {
        guard exercises.indices.contains(index), exercises.indices.contains(destination) else { return }
        exercises.swapAt(index, destination)
        persistExercises()
    }

    func replaceExercise(_ exercise: PlannedExercise) {
        replaceTargetId = exercise.id
        showAddExercise = true
    }

    func cycleSession() {
        let cycle: [WorkoutType] = [.pull, .push, .legs, .upper, .lower, .fullBody]
        let startIndex: Int
        if let current = workoutType, let idx = cycle.firstIndex(of: current) {
            startIndex = (idx + 1) % cycle.count
        } else {
            startIndex = 0
        }

        if isDemoModeActive {
            let next = cycle[startIndex]
            workoutType = next
            sessionName = "\(next.rawValue) Day"
            exercises = planManager?.exercises(for: next) ?? Self.demoFor(next)
            persistExercises()
            return
        }

        let availableEquipment = gymProfiles.active.equipment
        for offset in 0..<cycle.count {
            let candidate = cycle[(startIndex + offset) % cycle.count]
            let compatible = compatibleExercises(for: candidate, equipment: availableEquipment)
            guard !compatible.isEmpty else { continue }
            workoutType = candidate
            sessionName = "\(candidate.rawValue) Day"
            exercises = compatible
            persistExercises()
            return
        }
    }

    func repeatLast() {
        let history = recordedWorkoutHistory.sorted { $0.date > $1.date }
        guard let last = history.first else { return }
        sessionName = last.name
        workoutType = workoutTypeMatching(last.name)
        exercises = last.toPlannedExercises()
        persistExercises()
    }

    func trimToThirty() {
        // Keep focus lifts first, cap around 5 movements
        if exercises.count > 5 {
            exercises = Array(exercises.prefix(5))
            persistExercises(targetMinutes: planManager?.configuredDurationMinutes.map { min($0, 30) })
        }
    }

    func seedLightDemoIfNeeded() {
        // Only seed if history is empty — avoid fighting real data
        guard betterFit.getWorkoutHistory().isEmpty else { return }
        let demo = Workout(
            name: "Push A",
            exercises: [
                WorkoutExercise(
                    exercise: Exercise(
                        name: "Bench press",
                        equipmentRequired: .barbell,
                        muscleGroups: [.chest, .triceps]
                    ),
                    sets: [
                        ExerciseSet(reps: 8, weight: 60, isCompleted: true),
                        ExerciseSet(reps: 8, weight: 60, isCompleted: true),
                        ExerciseSet(reps: 6, weight: 65, isCompleted: true),
                    ]
                )
            ],
            date: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date(),
            duration: 48 * 60,
            isCompleted: true
        )
        betterFit.completeWorkout(demo, saveToHealthKit: false)
    }

    // MARK: - Demo data

    static let demoPullDay: [PlannedExercise] = [
        PlannedExercise(name: "Lat pulldown", category: .pull, sets: 3, reps: "8", targetWeight: "50 kg", muscleGroups: ["Lats"]),
        PlannedExercise(name: "Cable row", category: .pull, sets: 4, reps: "8", targetWeight: "64 kg", muscleGroups: ["Lats"]),
        PlannedExercise(name: "Barbell curl", category: .pull, sets: 4, reps: "8", targetWeight: "30 kg", muscleGroups: ["Biceps"]),
        PlannedExercise(name: "Hammer curls", category: .pull, sets: 3, reps: "12", targetWeight: "15 kg", muscleGroups: ["Biceps"]),
        PlannedExercise(name: "Face pull", category: .pull, sets: 3, reps: "15", targetWeight: "18 kg", muscleGroups: ["Rear delts"]),
        PlannedExercise(name: "Reverse fly", category: .pull, sets: 3, reps: "12", targetWeight: "10 kg", muscleGroups: ["Rear delts"]),
        PlannedExercise(name: "Cable wood chop", category: .compound, sets: 3, reps: "15", targetWeight: "20 kg", muscleGroups: ["Core"]),
    ]

    private static func demoFor(_ type: WorkoutType) -> [PlannedExercise] {
        switch type {
        case .push:
            return [
                PlannedExercise(name: "Bench press", category: .push, sets: 4, reps: "6", targetWeight: "70 kg", muscleGroups: ["Chest"]),
                PlannedExercise(name: "Overhead press", category: .push, sets: 3, reps: "8", targetWeight: "40 kg", muscleGroups: ["Shoulders"]),
                PlannedExercise(name: "Incline dumbbell press", category: .push, sets: 3, reps: "10", targetWeight: "28 kg", muscleGroups: ["Chest"]),
                PlannedExercise(name: "Lateral raise", category: .push, sets: 3, reps: "12", targetWeight: "12 kg", muscleGroups: ["Shoulders"]),
                PlannedExercise(name: "Tricep pushdown", category: .push, sets: 3, reps: "12", targetWeight: "25 kg", muscleGroups: ["Triceps"]),
            ]
        case .legs:
            return [
                PlannedExercise(name: "Back squat", category: .legs, sets: 4, reps: "5", targetWeight: "100 kg", muscleGroups: ["Quads"]),
                PlannedExercise(name: "Romanian deadlift", category: .legs, sets: 3, reps: "8", targetWeight: "80 kg", muscleGroups: ["Hamstrings"]),
                PlannedExercise(name: "Leg press", category: .legs, sets: 3, reps: "10", targetWeight: "160 kg", muscleGroups: ["Quads"]),
                PlannedExercise(name: "Walking lunge", category: .legs, sets: 3, reps: "12", targetWeight: "20 kg", muscleGroups: ["Glutes"]),
                PlannedExercise(name: "Calf raise", category: .legs, sets: 4, reps: "15", targetWeight: "60 kg", muscleGroups: ["Calves"]),
            ]
        case .cardio:
            return [
                PlannedExercise(name: "Treadmill intervals", category: .cardio, sets: 8, reps: "1", targetWeight: nil, muscleGroups: ["Cardio"]),
                PlannedExercise(name: "Row erg", category: .cardio, sets: 4, reps: "500m", targetWeight: nil, muscleGroups: ["Cardio"]),
                PlannedExercise(name: "Core circuit", category: .compound, sets: 3, reps: "12", targetWeight: nil, muscleGroups: ["Core"]),
            ]
        default:
            return demoPullDay
        }
    }
}
