import BetterFit
import SwiftUI

// MARK: - Log Past Workout Sheet

/// Native sheet for manually logging a past workout into history.
struct LogPastWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue

    let betterFit: BetterFit
    let theme: AppTheme
    let onSaved: () -> Void

    @State private var workoutName = "Strength Session"
    @State private var date = Date()
    @State private var durationMinutes = 45
    @State private var entries: [PastExerciseEntry] = [
        PastExerciseEntry(name: "Bench press", sets: 3, reps: 8, loadDisplay: 135, muscleGroups: [.chest, .triceps])
    ]
    @State private var newExerciseName = ""

    private var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    private let quickTemplates: [(String, [PastExerciseEntry])] = [
        (
            "Push Day",
            [
                PastExerciseEntry(name: "Bench press", sets: 4, reps: 8, loadDisplay: 135, muscleGroups: [.chest, .triceps]),
                PastExerciseEntry(name: "Overhead press", sets: 3, reps: 10, loadDisplay: 75, muscleGroups: [.shoulders, .triceps])
            ]
        ),
        (
            "Pull Day",
            [
                PastExerciseEntry(name: "Barbell row", sets: 4, reps: 8, loadDisplay: 135, muscleGroups: [.back, .lats]),
                PastExerciseEntry(name: "Barbell curl", sets: 3, reps: 10, loadDisplay: 65, muscleGroups: [.biceps])
            ]
        ),
        (
            "Legs Day",
            [
                PastExerciseEntry(name: "Back squat", sets: 4, reps: 6, loadDisplay: 185, muscleGroups: [.quads, .glutes]),
                PastExerciseEntry(name: "Romanian deadlift", sets: 3, reps: 8, loadDisplay: 155, muscleGroups: [.hamstrings, .glutes])
            ]
        ),
        (
            "Full Body",
            [
                PastExerciseEntry(name: "Goblet squat", sets: 3, reps: 10, loadDisplay: 50, muscleGroups: [.quads, .glutes]),
                PastExerciseEntry(name: "Push-up", sets: 3, reps: 15, loadDisplay: 0, muscleGroups: [.chest, .triceps])
            ]
        )
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick Preset") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: BFSpacing.sm) {
                            ForEach(quickTemplates, id: \.0) { preset in
                                Button {
                                    workoutName = preset.0
                                    entries = preset.1
                                } label: {
                                    Text(preset.0)
                                        .font(BFTypography.captionEmphasis)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(
                                            Capsule().fill(
                                                workoutName == preset.0
                                                    ? BFColors.accent
                                                    : BFColors.surfaceRaised(for: colorScheme)
                                            )
                                        )
                                        .foregroundStyle(
                                            workoutName == preset.0
                                                ? BFColors.accentInk
                                                : BFColors.textPrimary(for: colorScheme)
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("log-past-preset-\(preset.0.lowercased().replacingOccurrences(of: " ", with: "-"))")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("Session Details") {
                    TextField("Workout name", text: $workoutName)
                        .accessibilityIdentifier("log-past-name")
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                        .accessibilityIdentifier("log-past-date")
                    Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 5...240, step: 5)
                        .accessibilityIdentifier("log-past-duration")
                }

                Section("Exercises (\(entries.count))") {
                    ForEach($entries) { $entry in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Exercise name", text: $entry.name)
                                .font(BFTypography.bodyEmphasis)
                            HStack(spacing: 12) {
                                Stepper("\(entry.sets) sets", value: $entry.sets, in: 1...12)
                                    .font(BFTypography.footnote)
                            }
                            HStack(spacing: 12) {
                                Stepper("\(entry.reps) reps", value: $entry.reps, in: 1...100)
                                    .font(BFTypography.footnote)
                            }
                            HStack(spacing: 12) {
                                let step: Double = weightUnit == .lbs ? 5 : 2.5
                                let label = entry.loadDisplay > 0
                                    ? "\(BFFormat.trimmed(entry.loadDisplay)) \(weightUnit.rawValue)"
                                    : "Bodyweight"
                                Stepper("Load: \(label)", value: $entry.loadDisplay, in: 0...1500, step: step)
                                    .font(BFTypography.footnote)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        entries.remove(atOffsets: offsets)
                    }

                    HStack {
                        TextField("Add exercise (e.g. Pull-up)", text: $newExerciseName)
                            .accessibilityIdentifier("log-past-add-exercise-field")
                        Button("Add") {
                            let trimmed = newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            entries.append(
                                PastExerciseEntry(
                                    name: trimmed,
                                    sets: 3,
                                    reps: 10,
                                    loadDisplay: weightUnit == .lbs ? 45 : 20,
                                    muscleGroups: [.chest]
                                )
                            )
                            newExerciseName = ""
                        }
                        .disabled(newExerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("log-past-add-exercise-button")
                    }
                }
            }
            .navigationTitle("Log Past Workout")
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("log-past-workout-sheet")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveWorkout() }
                        .disabled(workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || entries.isEmpty)
                        .accessibilityIdentifier("log-past-save")
                }
            }
        }
    }

    private func saveWorkout() {
        let trimmedName = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !entries.isEmpty else { return }

        let workoutExercises: [WorkoutExercise] = entries.compactMap { entry in
            let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let weightKg: Double? = entry.loadDisplay > 0
                ? WeightUnitSetting.kg.convert(entry.loadDisplay, from: weightUnit)
                : nil
            let equipment: Equipment = weightKg == nil ? .bodyweight : .barbell
            let exercise = Exercise(
                name: name,
                equipmentRequired: equipment,
                muscleGroups: entry.muscleGroups
            )
            let sets = (0..<entry.sets).map { _ in
                ExerciseSet(reps: entry.reps, weight: weightKg, isCompleted: true, timestamp: date)
            }
            return WorkoutExercise(exercise: exercise, sets: sets)
        }

        guard !workoutExercises.isEmpty else { return }
        let workout = Workout(
            name: trimmedName,
            exercises: workoutExercises,
            date: date,
            duration: TimeInterval(durationMinutes * 60),
            isCompleted: true
        )
        betterFit.completeWorkout(workout, saveToHealthKit: false)
        NotificationCenter.default.post(name: .workoutCompleted, object: nil)
        onSaved()
        dismiss()
    }
}

private struct PastExerciseEntry: Identifiable {
    let id = UUID()
    var name: String
    var sets: Int
    var reps: Int
    var loadDisplay: Double
    var muscleGroups: [MuscleGroup]
}
