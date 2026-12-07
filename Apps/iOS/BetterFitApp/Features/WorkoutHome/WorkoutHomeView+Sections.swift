import SwiftUI
import BetterFit

// MARK: - Plan sections (Workout tab)

extension WorkoutHomeView {
    // MARK: - Top bar (title only)

    var topBar: some View {
        HStack(spacing: 10) {
            Text("Plan")
                .font(BFTypography.screenTitle)
                .tracking(BFTypography.displayTracking)
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
            Spacer(minLength: 0)
            BFIconButton(systemImage: "magnifyingglass", accessibilityLabel: "Search", action: onSearch)
            Button(action: onProfile) {
                Text(initials)
                    .font(BFTypography.captionEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(BFColors.surfaceRaised(for: colorScheme)))
                    .overlay {
                        Circle().stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile")
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.bottom, 14)
        .padding(.top, 8)
        .background(BFColors.background(for: colorScheme))
    }

    // MARK: - Header

    var header: some View {
        BFHeaderBlock(
            eyebrow: eyebrow,
            title: sessionName,
            specs: [
                BFSpecItem(value: "\(exercises.count)", label: "Exercises"),
                BFSpecItem(value: "\(plannedMinutes)'", label: "Planned"),
                BFSpecItem(value: "\(max(muscleCount, 1))", label: "Muscles"),
            ],
            yellow: theme.prefersYellowHeaders
        )
    }

    // MARK: - Quick actions

    var quickActions: some View {
        BFQuickActions(items: [
            BFQuickAction(
                systemImage: "dumbbell.fill",
                label: gymProfiles.active.name,
                accessibilityIdentifier: "plan-gym"
            ) {
                showGym = true
            },
            BFQuickAction(
                systemImage: isEditingWorkout ? "checkmark" : "pencil",
                label: isEditingWorkout ? "Done editing" : "Edit workout",
                accessibilityIdentifier: "plan-edit-workout"
            ) {
                isEditingWorkout.toggle()
            },
            BFQuickAction(systemImage: "arrow.left.arrow.right", label: "Swap session") {
                cycleSession()
            },
            BFQuickAction(systemImage: "arrow.counterclockwise", label: "Repeat last") {
                repeatLast()
            },
            BFQuickAction(systemImage: "clock", label: "Trim to 30 min") {
                trimToThirty()
            },
        ])
    }

    // MARK: - The work

    var workList: some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(
                label: "The work",
                trailing: "\(exercises.reduce(0) { $0 + $1.sets }) sets"
            )

            ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                HStack(spacing: 0) {
                    Button {
                        selectedExercise = exercise
                    } label: {
                        BFLedgerRow(
                            gutter: String(format: "%02d", index + 1),
                            gutterAccent: index == 0,
                            title: exercise.name,
                            meta: exerciseSummary(exercise, index: index),
                            accentEdge: index == 0
                        ) {
                            if !isEditingWorkout {
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(exercise.name)
                    .accessibilityValue(exerciseSummary(exercise, index: index))
                    .accessibilityIdentifier("plan-exercise-\(index)")
                    .contextMenu { exerciseActions(exercise, at: index) }

                    if isEditingWorkout {
                        Menu {
                            exerciseActions(exercise, at: index)
                        } label: {
                            Image(systemName: "ellipsis")
                                .frame(width: BFControlSize.minTapTarget, height: BFControlSize.minTapTarget)
                                .contentShape(Rectangle())
                                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                        }
                        .accessibilityLabel("Manage \(exercise.name)")
                        .accessibilityIdentifier("plan-exercise-actions-\(index)")
                    }
                }
            }

            BFAddRow { showAddExercise = true }
        }
    }

    private func exerciseSummary(_ exercise: PlannedExercise, index: Int) -> String {
        var parts = [exercise.displaySetsInfo]
        if index == 0 { parts.append("Focus exercise") }
        if let targetWeight = exercise.targetWeight { parts.append(targetWeight) }
        if supersets.isLinked(exercise.id) { parts.append("Superset") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func exerciseActions(_ exercise: PlannedExercise, at index: Int) -> some View {
        if index > 0 {
            Button { moveExercise(from: index, to: index - 1) } label: {
                Label("Move up", systemImage: "arrow.up")
            }
        }
        if index + 1 < exercises.count {
            Button { moveExercise(from: index, to: index + 1) } label: {
                Label("Move down", systemImage: "arrow.down")
            }
        }
        Button { selectedExercise = exercise } label: {
            Label("Edit sets", systemImage: "pencil")
        }
        Button { replaceExercise(exercise) } label: {
            Label("Swap exercise", systemImage: "arrow.triangle.2.circlepath")
        }
        if supersets.isLinked(exercise.id) {
            Button { supersets.unlink(exercise.id) } label: {
                Label("Break superset", systemImage: "link.badge.plus")
            }
        } else if index + 1 < exercises.count {
            Button { pairSuperset(currentIndex: index, withIndex: index + 1) } label: {
                Label("Superset with next", systemImage: "link")
            }
        }
        Button(role: .destructive) { remove(exercise) } label: {
            Label("Remove exercise", systemImage: "trash")
        }
    }

    // MARK: - Start something else

    var otherSessions: some View {
        let list = source == "suggested" ? suggested : frequent
        return VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(
                label: "Start something else",
                trailing: source == "suggested" ? "Based on recovery" : "Most used"
            )
            BFSourceSwitch(
                selection: $source,
                options: [("suggested", "Suggested"), ("frequent", "Frequent")]
            )

            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.name) { _, item in
                    let preview = previewForName(item.name)
                    BFLedgerRow(
                        systemImage: "dumbbell.fill",
                        title: item.name,
                        meta: item.meta,
                        dim: item.dim
                    ) {
                        Button {
                            if let preview { startPreview(preview) }
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(BFColors.accentText(for: colorScheme))
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(BFColors.surfaceRaised(for: colorScheme)))
                                .overlay {
                                    Circle().stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start \(item.name)")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let preview { workoutPreview = preview }
                    }

                }
            }
            .padding(.top, 8)
        }
    }
}
