import BetterFit
import SwiftUI

// MARK: - Workout Log Detail View

struct WorkoutLogDetailView: View {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue

    let workout: Workout
    let theme: AppTheme

    private var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    private var completedExercises: [WorkoutExercise] {
        workout.completedExercises
    }

    private var skippedExercises: [WorkoutExercise] {
        workout.skippedExercises
    }

    private var completedSetCount: Int {
        workout.completedSetCount
    }

    private var plannedSetCount: Int {
        workout.plannedSetCount
    }

    private var completedVolumeKg: Double {
        workout.completedVolumeKilograms
    }

    private var isPartialSession: Bool {
        completedSetCount > 0 && plannedSetCount > completedSetCount
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headerSlab
                content
            }
            .padding(.bottom, 64)
        }
        .bfBackground(theme: theme)
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("workout-log-detail")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareSummaryText) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share workout")
                .accessibilityIdentifier("workout-detail-share")
            }
        }
    }

    private var shareSummaryText: String {
        let duration = WorkoutLogFormatting.sessionDuration(workout.validDuration) ?? "—"
        let volume = WorkoutLogFormatting.compactVolume(kilograms: completedVolumeKg, unit: weightUnit) ?? "0"
        var lines = [
            "BetterFit · \(workout.name) (\(dateLabel))",
            "\(duration) · \(volume) \(weightUnit.rawValue) · \(completedSetCount) sets"
        ]
        for exercise in completedExercises {
            let best = WorkoutLogFormatting.bestSetLabel(for: exercise, unit: weightUnit) ?? ""
            lines.append("• \(exercise.exercise.name): \(exercise.completedSetCount) sets \(best)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Header Slab

    private var headerSlab: some View {
        BFSlab {
            VStack(alignment: .leading, spacing: 0) {
                BFEyebrow(
                    text: dateLabel,
                    color: BFColors.identityInk.opacity(0.62)
                )

                Text(workout.name)
                    .font(BFTypography.display)
                    .tracking(BFTypography.displayTracking)
                    .foregroundStyle(BFColors.identityInk)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 10)
                    .accessibilityIdentifier("workout-detail-title")

                BFSpecStrip(
                    items: [
                        BFSpecItem(
                            value: WorkoutLogFormatting.sessionDuration(workout.validDuration) ?? "—",
                            label: "Duration",
                            accessibilityIdentifier: "workout-detail-duration"
                        ),
                        BFSpecItem(
                            value: WorkoutLogFormatting.compactVolume(
                                kilograms: completedVolumeKg,
                                unit: weightUnit
                            ) ?? "—",
                            label: "Volume \(weightUnit.rawValue)",
                            accessibilityIdentifier: "workout-detail-volume"
                        ),
                        BFSpecItem(
                            value: "\(completedSetCount)",
                            label: completedSetCount == 1 ? "Set" : "Sets"
                        )
                    ],
                    ink: BFColors.identityInk
                )
                .padding(.top, 10)

                if let sessionNote {
                    Text(sessionNote)
                        .font(BFTypography.footnoteEmphasis)
                        .foregroundStyle(BFColors.identityInk)
                        .padding(.top, 14)
                        .overlay(alignment: .top) {
                            Rectangle()
                                .fill(BFColors.identityInk.opacity(0.2))
                                .frame(height: 1.5)
                        }
                        .padding(.top, 16)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var sessionNote: String? {
        if isPartialSession {
            return "Partial session · \(completedSetCount) of \(plannedSetCount) planned sets logged."
        }
        if completedSetCount == 0 {
            return "Saved with no completed sets."
        }
        return nil
    }

    // MARK: - Content

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            if completedExercises.isEmpty {
                BFSectionRule(label: "Completed sets", trailing: "0 sets")
                BFEmptyState(
                    systemImage: "checklist",
                    title: "No completed sets recorded",
                    message: emptySetsMessage
                )
                .accessibilityIdentifier("workout-detail-empty-sets")
            } else {
                BFSectionRule(
                    label: "What you lifted",
                    trailing: completedExercises.count == 1
                        ? "1 exercise"
                        : "\(completedExercises.count) exercises"
                )

                ForEach(Array(completedExercises.enumerated()), id: \.element.id) { index, workoutExercise in
                    exerciseSection(workoutExercise, index: index)
                }
            }

            if !skippedExercises.isEmpty {
                BFSectionRule(
                    label: "Not logged",
                    trailing: skippedExercises.count == 1
                        ? "1 exercise"
                        : "\(skippedExercises.count) exercises"
                )

                ForEach(skippedExercises) { skipped in
                    let plannedCount = skipped.sets.count
                    let meta = plannedCount > 0
                        ? "0 of \(plannedCount) \(plannedCount == 1 ? "set" : "sets") logged"
                        : "Not logged"
                    BFLedgerRow(
                        title: skipped.exercise.name,
                        meta: meta,
                        dim: true
                    )
                    .accessibilityIdentifier("workout-detail-skipped-\(skipped.id.uuidString)")
                }
            }
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
    }

    private var emptySetsMessage: String {
        if workout.exercises.isEmpty {
            return "This saved workout has no recorded exercises."
        }
        return "No sets were logged in this session. Unlogged planned sets are not counted in your totals."
    }

    // MARK: - Exercise Breakdown

    private func exerciseSection(_ workoutExercise: WorkoutExercise, index: Int) -> some View {
        let loggedSets = workoutExercise.completedSets
        let plannedCount = workoutExercise.sets.count
        let volumeText = WorkoutLogFormatting.compactVolume(
            kilograms: workoutExercise.completedVolumeKilograms,
            unit: weightUnit
        )

        return VStack(alignment: .leading, spacing: 0) {
            BFLedgerRow(
                gutter: String(format: "%02d", index + 1),
                title: workoutExercise.exercise.name,
                meta: exerciseMeta(
                    loggedCount: loggedSets.count,
                    plannedCount: plannedCount,
                    bestLabel: WorkoutLogFormatting.bestSetLabel(for: workoutExercise, unit: weightUnit)
                )
            ) {
                if let volumeText {
                    BFLedgerTrailing(value: volumeText, meta: weightUnit.rawValue)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(loggedSets.enumerated()), id: \.element.id) { setIdx, set in
                    setDetailRow(set, exerciseIndex: index, setIndex: setIdx)
                }

                if let notes = workoutExercise.notes?.trimmingCharacters(in: .whitespacesAndNewlines),
                    !notes.isEmpty {
                    Text(notes)
                        .font(BFTypography.footnote)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                        .padding(.top, 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.leading, 46)
            .padding(.bottom, 14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-detail-exercise-\(index)")
    }

    private func setDetailRow(_ set: ExerciseSet, exerciseIndex: Int, setIndex: Int) -> some View {
        WorkoutLogSetRow(
            number: setIndex + 1,
            summary: WorkoutLogFormatting.setSummary(set, unit: weightUnit),
            volume: WorkoutLogFormatting.setVolume(set, unit: weightUnit)
        )
        .accessibilityIdentifier("workout-detail-set-\(exerciseIndex)-\(setIndex)")
    }

    // MARK: - Helpers

    private var dateLabel: String {
        workout.date.formatted(
            .dateTime
                .weekday(.abbreviated)
                .day()
                .month(.abbreviated)
                .hour()
                .minute()
        )
    }

    private func exerciseMeta(loggedCount: Int, plannedCount: Int, bestLabel: String?) -> String {
        let setsPart: String
        if plannedCount > loggedCount {
            setsPart = "\(loggedCount) of \(plannedCount) sets"
        } else {
            setsPart = loggedCount == 1 ? "1 set" : "\(loggedCount) sets"
        }
        if let bestLabel {
            return "\(setsPart) · \(bestLabel)"
        }
        return setsPart
    }
}

// MARK: - Set Detail Row

private struct WorkoutLogSetRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let number: Int
    let summary: String
    let volume: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Set \(number)")
                .font(BFTypography.footnoteEmphasis)
                .monospacedDigit()
                .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                .frame(minWidth: 44, alignment: .leading)

            Text(summary)
                .font(BFTypography.subheadlineEmphasis)
                .monospacedDigit()
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if let volume {
                Text(volume)
                    .font(BFTypography.caption)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.small, style: .continuous)
                .fill(BFColors.surface(for: colorScheme))
        )
        .overlay {
            RoundedRectangle(cornerRadius: BFRadius.small, style: .continuous)
                .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        if let volume {
            return "Set \(number), \(summary), volume \(volume)"
        }
        return "Set \(number), \(summary)"
    }
}

#Preview {
    let bench = Exercise(
        name: "Bench Press",
        equipmentRequired: .barbell,
        muscleGroups: [.chest, .triceps]
    )
    let pullup = Exercise(
        name: "Pull-ups",
        equipmentRequired: .bodyweight,
        muscleGroups: [.lats, .biceps]
    )
    let row = Exercise(
        name: "Cable Row",
        equipmentRequired: .cable,
        muscleGroups: [.back]
    )
    let sample = Workout(
        name: "Upper Push",
        exercises: [
            WorkoutExercise(
                exercise: bench,
                sets: [
                    ExerciseSet(reps: 8, weight: 60, isCompleted: true),
                    ExerciseSet(reps: 6, weight: 65, isCompleted: true),
                    ExerciseSet(reps: 8, weight: 60, isCompleted: false)
                ],
                notes: "Paused reps on last set."
            ),
            WorkoutExercise(
                exercise: pullup,
                sets: [
                    ExerciseSet(reps: 10, weight: nil, isCompleted: true)
                ]
            ),
            WorkoutExercise(
                exercise: row,
                sets: [
                    ExerciseSet(reps: 10, weight: 50, isCompleted: false)
                ]
            )
        ],
        date: Date(),
        duration: 42 * 60,
        isCompleted: true
    )

    return NavigationStack {
        WorkoutLogDetailView(workout: sample, theme: .defaultTheme)
    }
    .preferredColorScheme(.dark)
}
