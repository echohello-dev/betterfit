import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - Sections

extension ActiveSessionView {

    // MARK: - Top bar

    var topBar: some View {
        let latestBPM = heartRate.last?.bpm.formatted(.number.precision(.fractionLength(0)))
        return HStack(spacing: 12) {
            Button {
                closeSession()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to plan")

            VStack(alignment: .leading, spacing: 3) {
                Text(workout?.name ?? "Workout")
                    .accessibilityIdentifier("session-workout-title")
                    .accessibilityValue(workout?.duration.map { "Planned for \(($0 / 60).formatted()) minutes" } ?? "")
                    .font(BFTypography.headline)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill")
                        .accessibilityHidden(true)
                    Text("\(latestBPM ?? "—") BPM")
                        .accessibilityLabel("Heart rate")
                        .accessibilityValue(latestBPM.map { "\($0) beats per minute" } ?? "No reading")
                        .accessibilityIdentifier("session-heart-rate")
                }
                .font(BFTypography.captionEmphasis)
                .monospacedDigit()
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }

            Spacer(minLength: 0)
            TimelineView(.periodic(from: startedAt, by: 1)) { context in
                let seconds = max(0, context.date.timeIntervalSince(startedAt).rounded(.down))
                Text(Duration.seconds(seconds), format: .time(pattern: .hourMinuteSecond(padHourToLength: 2)))
                    .font(BFTypography.elapsedTime)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    .accessibilityIdentifier("session-elapsed-time")
            }
            .padding(.trailing, 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, BFSpacing.sm)
        .padding(.bottom, 10)
    }

    // MARK: - Exercise header

    func exerciseHeader(_ we: WorkoutExercise) -> some View {
        let total = max(setCount(for: we), 1)
        let currentSet = min(session.setIndex + 1, total)
        return VStack(alignment: .leading, spacing: 0) {
            BFEyebrow(
                text: "Exercise \(String(format: "%02d", session.exerciseIndex + 1)) · \(regionLabel(we))",
                color: BFColors.accentText(for: colorScheme)
            )
            Text(we.exercise.name)
                .font(BFTypography.largeTitle)
                .tracking(BFTypography.displayTracking)
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                .padding(.top, 8)

            if let previousLine = previousPerformanceLine(for: we) {
                Text(previousLine)
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    .padding(.top, 4)
                    .accessibilityIdentifier("session-previous-performance")
            }

            Text("Set \(currentSet) of \(total)")
                .font(BFTypography.eyebrow)
                .textCase(.uppercase)
                .tracking(BFTypography.labelTracking)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                .padding(.top, 18)

            HStack(spacing: 12) {
                headerField(
                    label: "Weight",
                    unit: weightUnit.rawValue,
                    focus: .headerLoad,
                    keyboard: .decimalPad,
                    text: headerLoadDraft(for: we),
                    onCommit: { commitHeaderLoad(we: we) }
                )
                headerField(
                    label: "Reps",
                    unit: nil,
                    focus: .headerReps,
                    keyboard: .numberPad,
                    text: headerRepsDraft(for: we),
                    onCommit: { commitHeaderReps(we: we) }
                )
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(BFColors.separator(for: colorScheme))
                .frame(height: 1)
        }
    }

    func headerField(
        label: String,
        unit: String?,
        focus: FieldFocus,
        keyboard: UIKeyboardType,
        text: Binding<String>,
        onCommit: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(BFTypography.eyebrow)
                .textCase(.uppercase)
                .tracking(BFTypography.labelTracking)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            HStack(spacing: 4) {
                TextField("0", text: text)
                    .keyboardType(keyboard)
                    .font(BFTypography.stepperValue)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .focused($focusedField, equals: focus)
                    .onSubmit(onCommit)
                    .onChange(of: focusedField) { oldValue, _ in
                        if oldValue == focus { onCommit() }
                    }
                if let unit {
                    Text(unit)
                        .font(BFTypography.subheadlineEmphasis)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .fill(BFColors.surfaceRaised(for: colorScheme))
            )
            .overlay {
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .stroke(
                        focusedField == focus
                            ? BFColors.accent
                            : BFColors.border(for: colorScheme),
                        lineWidth: focusedField == focus ? 1.5 : 1
                    )
            }
        }
        .frame(maxWidth: .infinity)
    }

    func regionLabel(_ we: WorkoutExercise) -> String {
        we.exercise.muscleGroups.first?.rawValue.capitalized ?? "Lift"
    }

    func previousPerformanceLine(for we: WorkoutExercise) -> String? {
        guard let history = betterFit?.getWorkoutHistory() else { return nil }
        guard let previous = ExerciseNoteStore.previousPerformance(
            for: we.exercise.name,
            in: history,
            excludingWorkoutID: workout?.id
        ),
            let best = previous.bestSet
        else {
            return nil
        }
        let summary = WorkoutLogFormatting.setSummary(best, unit: weightUnit)
        return "Previous best · \(summary)"
    }

    // MARK: - Rest

    func restBar(until deadline: Date) -> some View {
        HStack(spacing: 12) {
            Text("Rest")
                .font(BFTypography.footnoteEmphasis)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = max(0, deadline.timeIntervalSince(context.date).rounded(.up))
                Text(Duration.seconds(seconds), format: .time(pattern: .minuteSecond(padMinuteToLength: 2)))
                    .font(BFTypography.statMedium)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
            }
            Spacer()
            Button("+15s") {
                session.restDeadline = deadline.addingTimeInterval(15)
            }
            .font(BFTypography.footnoteEmphasis)
            .foregroundStyle(BFColors.accentText(for: colorScheme))
            Button("Skip") {
                stopRest()
            }
            .font(BFTypography.footnoteEmphasis)
            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.vertical, 12)
        .background(BFColors.surfaceRaised(for: colorScheme))
    }

    // MARK: - Quick actions

    func quickActions(_ we: WorkoutExercise, onShowExercises: @escaping () -> Void) -> some View {
        let items: [BFQuickAction] = [
            BFQuickAction(systemImage: "list.bullet", label: "Exercises", action: onShowExercises),
            BFQuickAction(
                systemImage: "circle.grid.cross",
                label: "Plates",
                accessibilityIdentifier: "session-plate-calculator"
            ) {
                commitFocusedField()
                focusedField = nil
                showPlateCalculator = true
            },
            BFQuickAction(systemImage: "doc.on.doc", label: "Same for all sets") {
                applyCurrentToAll(we)
            },
            BFQuickAction(systemImage: "timer", label: "Rest \(preferredRest)s") {
                startRest()
            }
        ]
        return BFQuickActions(items: items)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }

    // MARK: - Finish

    var finishButton: some View {
        Button {
            showFinish = true
        } label: {
            Text("Finish workout")
                .font(BFTypography.subheadlineEmphasis)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                .frame(maxWidth: .infinity)
                .frame(height: BFControlSize.buttonMedium)
                .overlay {
                    RoundedRectangle(cornerRadius: BFRadius.button, style: .continuous)
                        .stroke(BFColors.borderStrong(for: colorScheme), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.top, 26)
    }

    // MARK: - Dock

    var dock: some View {
        Group {
            #if compiler(>=6.2)
                if #available(iOS 26.0, *) {
                    GlassEffectContainer(spacing: 0) { dockButtons }
                } else {
                    dockButtons
                }
            #else
                dockButtons
            #endif
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.vertical, BFSpacing.sm)
    }

    private var dockButtons: some View {
        let complete = current.map { loggedCount(for: $0) >= setCount(for: $0) } ?? true
        return HStack(spacing: BFSpacing.sm) {
            BFDockPrimaryButton(
                title: complete
                    ? "Next exercise"
                    : "Log \(displayLoad(weight)) × \(reps)",
                systemImage: complete ? "arrow.right" : "checkmark",
                standalone: false,
                usesLiquidGlass: true
            ) {
                if complete {
                    advanceExercise()
                } else {
                    logCurrentSet()
                }
            }
            .accessibilityIdentifier("session-primary-action")

            BFDockButton(systemImage: "timer", label: "Start rest timer", usesLiquidGlass: true) {
                startRest()
            }
            if let current {
                sessionEditMenu(current)
            }
        }
    }

    private func sessionEditMenu(_ exercise: WorkoutExercise) -> some View {
        let canChangeExercise = loggedCount(for: exercise) == 0
        let hasSuperset = isSuperset(exercise.id)
        let removableSet = (0..<setCount(for: exercise)).last { !isSetCompleted(we: exercise, index: $0) }
        return Menu {
            Button("Add set", systemImage: "plus") { addSet(to: exercise) }
            if let removableSet, setCount(for: exercise) > 1 {
                Button("Remove set", systemImage: "minus", role: .destructive) {
                    removeSet(we: exercise, index: removableSet)
                }
            }
            Divider()
            Button("Add exercise", systemImage: "plus.circle") { showAddExercise = true }
            Button("Swap exercise", systemImage: "arrow.triangle.2.circlepath") {
                replacementID = exercise.id
                showAddExercise = true
            }
            .disabled(!canChangeExercise)
            Button(hasSuperset ? "Unlink superset" : "Superset next", systemImage: "link") {
                toggleSuperset(withNextOf: exercise.id)
            }
            .disabled(!hasSuperset && session.exerciseIndex + 1 >= exercises.count)
            Button("Remove exercise", systemImage: "trash", role: .destructive) {
                removeExercise(exercise)
            }
            .disabled(!canChangeExercise)
        } label: {
            BFDockIcon(systemImage: "ellipsis", usesLiquidGlass: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Workout editing options")
    }

    var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "dumbbell")
                .font(.system(size: 40))
                .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            Text("No exercises planned")
                .font(BFTypography.headline)
            Text("Add a lift to start logging sets.")
                .font(BFTypography.subheadline)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            Button("Add exercise") { showAddExercise = true }
                .buttonStyle(.bfPrimary)
                .padding(.horizontal, 40)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
