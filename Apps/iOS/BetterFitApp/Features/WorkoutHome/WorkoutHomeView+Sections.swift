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
                BFSpecItem(value: exercises.isEmpty ? "0'" : "\(plannedMinutes)'", label: "Planned"),
                BFSpecItem(value: "\(muscleCount)", label: "Muscles")
            ],
            yellow: theme.prefersYellowHeaders
        ) {
            TimelineView(.everyMinute) { context in
                let weekday = Calendar.autoupdatingCurrent.component(.weekday, from: context.date)
                PlanDayArtwork(weekday: weekday, onYellow: theme.prefersYellowHeaders)
                    .id(weekday)
            }
        }
    }

    // MARK: - Quick actions

    var quickActions: some View {
        var items: [BFQuickAction] = [
            BFQuickAction(
                systemImage: "dumbbell.fill",
                label: gymProfiles.active.name,
                accessibilityIdentifier: "plan-gym"
            ) {
                showGym = true
            },
            BFQuickAction(
                systemImage: "slider.horizontal.3",
                label: "Customize",
                accessibilityIdentifier: "plan-customize"
            ) {
                showCustomizer = true
            },
            BFQuickAction(systemImage: "arrow.left.arrow.right", label: "Swap session") {
                cycleSession()
            }
        ]
        if !recordedWorkoutHistory.isEmpty {
            items.append(
                BFQuickAction(systemImage: "arrow.counterclockwise", label: "Repeat last") {
                    repeatLast()
                }
            )
        }
        if exercises.count > 5 {
            items.append(
                BFQuickAction(systemImage: "clock", label: "Trim to 30 min") {
                    trimToThirty()
                }
            )
        }
        return BFQuickActions(items: items)
    }

    // MARK: - The work

    @ViewBuilder
    var workList: some View {
        let totalSets = exercises.reduce(0) { $0 + $1.sets }
        let trailingText = exercises.isEmpty ? "0 sets" : "\(totalSets) sets · Swipe to edit"
        BFSectionRule(label: "The work", trailing: trailingText)
            .bfLedgerListRow()

        if exercises.isEmpty {
            BFEmptyState(
                systemImage: todayPlan?.isRest == true ? "moon.zzz" : "dumbbell",
                title: todayPlan?.isRest == true ? "Scheduled rest day" : "No exercises planned",
                message: "Add an exercise below, update your gym equipment, or pick a suggested session."
            )
            .accessibilityIdentifier("home-work-empty-state")
            .bfLedgerListRow()
        }

        ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
            let summary = exerciseSummary(exercise, index: index)
            Button {
                selectedExercise = exercise
            } label: {
                BFLedgerRow(
                    gutter: String(format: "%02d", index + 1),
                    gutterAccent: index == 0,
                    thumbnail: ExerciseDemoThumbnail.image(
                        for: exercise.name, style: exerciseDemoStyle, colorScheme: colorScheme
                    ),
                    title: exercise.name,
                    meta: summary,
                    accentEdge: index == 0
                ) {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(exercise.name)
            .accessibilityValue(summary)
            .accessibilityIdentifier("plan-exercise-\(index)")
            .swipeActions(edge: .leading) {
                Button { selectedExercise = exercise } label: {
                    Label("Edit sets", systemImage: "pencil")
                }
                .tint(BFColors.textSecondary(for: .light))
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) { remove(exercise) } label: {
                    Label("Remove exercise", systemImage: "trash")
                }
                .tint(BFColors.surfaceRaised(for: .dark))
                Button { replaceExercise(exercise) } label: {
                    Label("Swap exercise", systemImage: "arrow.triangle.2.circlepath")
                }
                .tint(BFColors.textSecondary(for: .light))
            }
            .contextMenu { exerciseOrderActions(exercise, at: index) }
            .bfLedgerListRow()
        }

        BFAddRow { showAddExercise = true }
            .bfLedgerListRow()
    }

    private func exerciseSummary(_ exercise: PlannedExercise, index: Int) -> String {
        var parts = [exercise.displaySetsInfo]
        if index == 0 { parts.append("Focus exercise") }
        if let targetWeight = exercise.targetWeight { parts.append(targetWeight) }
        if supersets.isLinked(exercise.id) { parts.append("Superset") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func exerciseOrderActions(_ exercise: PlannedExercise, at index: Int) -> some View {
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
        if supersets.isLinked(exercise.id) {
            Button { supersets.unlink(exercise.id) } label: {
                Label("Break superset", systemImage: "link.badge.plus")
            }
        } else if index + 1 < exercises.count {
            Button { pairSuperset(currentIndex: index, withIndex: index + 1) } label: {
                Label("Superset with next", systemImage: "link")
            }
        }
    }

    // MARK: - Start something else

    var otherSessions: some View {
        let list = otherSessionOptions
        let trailingLabel: String = {
            if source == "suggested" {
                return isDemoModeActive ? "Based on recovery" : "Fits \(gymProfiles.active.name)"
            }
            return list.isEmpty ? "Your history" : "Most used"
        }()

        return VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(label: "Start something else", trailing: trailingLabel)
            BFSourceSwitch(
                selection: $source,
                options: [("suggested", "Suggested"), ("frequent", "Frequent")]
            )

            if list.isEmpty {
                otherSessionsEmptyState
                    .padding(.top, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                        let thumbnail = item.preview.exercises.lazy.compactMap {
                            ExerciseDemoThumbnail.image(
                                for: $0.name,
                                style: exerciseDemoStyle,
                                colorScheme: colorScheme
                            )
                        }.first
                        BFLedgerRow(
                            systemImage: "dumbbell.fill",
                            thumbnail: thumbnail,
                            title: item.name,
                            titleIdentifier: "home-\(source)-row-\(index)",
                            meta: item.meta,
                            dim: item.dim
                        ) {
                            Button {
                                startPreview(item.preview)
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
                            workoutPreview = item.preview
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private var otherSessionsEmptyState: some View {
        if source == "frequent" {
            BFEmptyState(
                systemImage: "clock.arrow.circlepath",
                title: "No frequent workouts yet",
                message: "Finish a workout and your repeat sessions will appear here for one-tap restart."
            )
            .accessibilityIdentifier("home-frequent-empty-state")
        } else {
            BFEmptyState(
                systemImage: "dumbbell",
                title: "No matching sessions",
                message: "Update your gym equipment to see more workout options for \(gymProfiles.active.name)."
            )
            .accessibilityIdentifier("home-suggested-empty-state")
        }
    }
}
