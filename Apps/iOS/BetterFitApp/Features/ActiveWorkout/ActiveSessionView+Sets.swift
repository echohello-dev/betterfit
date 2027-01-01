import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - Sets

extension ActiveSessionView {

    // MARK: - Sets section

    @ViewBuilder
    func setsSection(_ exercise: WorkoutExercise) -> some View {
        let total = setCount(for: exercise)
        let done = loggedCount(for: exercise)
        BFSectionRule(label: "This exercise", trailing: "\(done) of \(total) logged")
            .bfLedgerListRow()
            .id("session-sets")
        ForEach(0..<total, id: \.self) { index in
            setRow(we: exercise, index: index)
                .bfLedgerListRow()
        }
        BFAddRow(label: "Add a set") { addSet(to: exercise) }
            .bfLedgerListRow()

        ExertionRatingControl(rating: exertionBinding(for: exercise))
            .padding(.top, BFSpacing.md)
            .padding(.bottom, BFSpacing.xs)
            .bfLedgerListRow()

        ExerciseNoteField(
            exerciseName: exercise.exercise.name,
            note: noteBinding(for: exercise),
            initiallyExpanded: false
        )
        .padding(.bottom, BFSpacing.sm)
        .bfLedgerListRow()
    }

    private func setType(for we: WorkoutExercise, index: Int) -> SetType {
        if let local = setTypes[we.id]?[index] { return local }
        if we.sets.indices.contains(index) { return we.sets[index].setType }
        return .normal
    }

    private func setTypeBinding(for we: WorkoutExercise, index: Int) -> Binding<SetType> {
        Binding(
            get: { setType(for: we, index: index) },
            set: { next in
                var map = setTypes[we.id] ?? [:]
                map[index] = next
                setTypes[we.id] = map
                if var updatedWorkout = workout,
                    let exIdx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }),
                    updatedWorkout.exercises[exIdx].sets.indices.contains(index) {
                    updatedWorkout.exercises[exIdx].sets[index].setType = next
                    betterFit?.updateActiveWorkout(updatedWorkout)
                    onCheckpoint?()
                }
            }
        )
    }

    private func exertionBinding(for we: WorkoutExercise) -> Binding<ExertionRating?> {
        Binding(
            get: { exertionRatings[we.id] ?? we.exertionRating },
            set: { next in
                exertionRatings[we.id] = next
                if var updatedWorkout = workout,
                    let exIdx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }) {
                    updatedWorkout.exercises[exIdx].exertionRating = next
                    betterFit?.updateActiveWorkout(updatedWorkout)
                    onCheckpoint?()
                }
            }
        )
    }

    private func noteBinding(for we: WorkoutExercise) -> Binding<String> {
        Binding(
            get: { exerciseNotes[we.id] ?? we.notes ?? "" },
            set: { next in
                exerciseNotes[we.id] = next
                if var updatedWorkout = workout,
                    let exIdx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }) {
                    let trimmed = next.trimmingCharacters(in: .whitespacesAndNewlines)
                    updatedWorkout.exercises[exIdx].notes = trimmed.isEmpty ? nil : next
                    betterFit?.updateActiveWorkout(updatedWorkout)
                }
            }
        )
    }

    func setRow(we: WorkoutExercise, index: Int) -> some View {
        let logged = isSetCompleted(we: we, index: index)
        let isCurrent = index == session.setIndex && !logged
        return HStack(spacing: 8) {
            SetTypeBadgeMenu(setType: setTypeBinding(for: we, index: index), index: index)
                .disabled(logged)

            Button {
                if !logged {
                    selectSet(we: we, index: index)
                }
            } label: {
                Text(String(format: "%02d", index + 1))
                    .font(BFTypography.gutter)
                    .foregroundStyle(
                        isCurrent
                            ? BFColors.accentText(for: colorScheme)
                            : BFColors.textTertiary(for: colorScheme)
                    )
                    .frame(width: 24, alignment: .leading)
            }
            .buttonStyle(.plain)

            // Editable weight
            setInputField(
                text: setLoadDraft(we: we, index: index),
                unit: weightUnit.rawValue,
                focus: .setLoad(index),
                keyboard: .decimalPad,
                enabled: !logged,
                identifier: "session-set-load-\(index)",
                onCommit: { commitSetLoad(we: we, index: index) }
            )

            Text("×")
                .font(BFTypography.subheadlineEmphasis)
                .foregroundStyle(BFColors.textTertiary(for: colorScheme))

            // Editable reps
            setInputField(
                text: setRepsDraft(we: we, index: index),
                unit: nil,
                focus: .setReps(index),
                keyboard: .numberPad,
                enabled: !logged,
                identifier: "session-set-reps-\(index)",
                onCommit: { commitSetReps(we: we, index: index) }
            )

            if logged {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(BFColors.accentInk, BFColors.workoutSuccess)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Set logged")
            } else {
                // Play = complete/log this set
                Button {
                    completeSet(we: we, index: index)
                } label: {
                    Image(systemName: isCurrent ? "play.circle.fill" : "play.circle")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(BFColors.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Complete set \(index + 1)")
                .accessibilityIdentifier("session-complete-set-\(index)")
            }
        }
        .padding(.vertical, 12)
        .background(logged ? BFColors.workoutSuccess.opacity(0.10) : .clear)
        .animation(.easeOut(duration: 0.22), value: logged)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BFColors.separator(for: colorScheme))
                .frame(height: 1)
        }
        .overlay(alignment: .leading) {
            if isCurrent {
                Rectangle()
                    .fill(BFColors.accent)
                    .frame(width: 3)
                    .offset(x: -BFSpacing.pageHorizontal)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session-set-\(index)")
        .swipeActions(edge: .leading) {
            if !logged {
                Button {
                    selectSet(we: we, index: index)
                    focusedField = .setLoad(index)
                } label: {
                    Label("Edit set", systemImage: "pencil")
                }
                .tint(BFColors.textSecondary(for: .light))
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            setTrailingActions(we: we, index: index, logged: logged)
        }
    }

    @ViewBuilder
    private func setTrailingActions(we: WorkoutExercise, index: Int, logged: Bool) -> some View {
        if logged {
            Button {
                unmarkSet(we: we, index: index)
            } label: {
                Label("Unlog set", systemImage: "arrow.uturn.backward")
            }
            .tint(BFColors.textSecondary(for: .light))
        } else if setCount(for: we) > 1 {
            Button(role: .destructive) {
                removeSet(we: we, index: index)
            } label: {
                Label("Remove set", systemImage: "trash")
            }
            .tint(BFColors.surfaceRaised(for: .dark))
            .accessibilityIdentifier("session-remove-set-\(index)")
        }
    }

    func setInputField(
        text: Binding<String>,
        unit: String?,
        focus: FieldFocus,
        keyboard: UIKeyboardType,
        enabled: Bool,
        identifier: String,
        onCommit: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 4) {
            TextField("0", text: text)
                .accessibilityIdentifier(identifier)
                .keyboardType(keyboard)
                .font(BFTypography.setValue)
                .minimumScaleFactor(0.7)
                .foregroundStyle(
                    enabled
                        ? BFColors.textPrimary(for: colorScheme)
                        : BFColors.textSecondary(for: colorScheme)
                )
                .multilineTextAlignment(.trailing)
                .disabled(!enabled)
                .focused($focusedField, equals: focus)
                .onSubmit(onCommit)
                .onChange(of: focusedField) { oldValue, _ in
                    if oldValue == focus { onCommit() }
                }
            if let unit {
                Text(unit)
                    .font(BFTypography.captionEmphasis)
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minWidth: 92)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .fill(BFColors.surfaceRaised(for: colorScheme).opacity(enabled ? 1 : 0.5))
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

    // MARK: - Set editing

    private func selectSet(we: WorkoutExercise, index: Int) {
        defer { onCheckpoint?() }
        commitFocusedField()
        session.setIndex = index
        loadDefaults(for: we)
    }

    func loadDefaults(for we: WorkoutExercise) {
        let pair = setValues(for: we, index: session.setIndex)
        weight = pair.load
        reps = pair.reps
        syncDraftsFromModel(we: we)
    }

    func updateSet(we: WorkoutExercise, index: Int, load: Double, reps: Int, includeFollowing: Bool = false) {
        defer { onCheckpoint?() }
        guard !isSetCompleted(we: we, index: index) else { return }

        let safeLoad = load
        let safeReps = max(1, reps)

        var overrides = session.setOverrides[we.id] ?? defaultSets(for: we)
        let total = max(overrides.count, setCount(for: we), index + 1)
        while overrides.count < total {
            let prev = overrides.last ?? (safeLoad, safeReps)
            overrides.append(prev)
        }

        let end = includeFollowing ? overrides.count : index + 1
        for setIdx in index..<end where !isSetCompleted(we: we, index: setIdx) {
            overrides[setIdx] = (safeLoad, safeReps)
        }
        session.setOverrides[we.id] = overrides

        if (index..<end).contains(session.setIndex), !isSetCompleted(we: we, index: session.setIndex) {
            weight = safeLoad
            self.reps = safeReps
        }
        syncDraftsFromModel(we: we)
    }

    /// Complete (log) a specific set via the row play button.
    func completeSet(we: WorkoutExercise, index: Int) {
        guard (0..<setCount(for: we)).contains(index), !isSetCompleted(we: we, index: index) else { return }
        commitFocusedField()
        focusedField = nil

        let pair = setValues(for: we, index: index)
        session.setIndex = index
        weight = pair.load
        reps = pair.reps
        markSetCompleted(we: we, index: index, load: pair.load, reps: pair.reps)
    }

    func bumpSet(we: WorkoutExercise, loadDelta: Double, repsDelta: Int) {
        let pair = setValues(for: we, index: session.setIndex)
        let newLoad = max(0, roundedToTenth(pair.load + loadDelta))
        let newReps = max(1, pair.reps + repsDelta)
        updateSet(we: we, index: session.setIndex, load: newLoad, reps: newReps)
    }

    func logCurrentSet() {
        guard let we = current else { return }
        // Complete whatever set is currently selected.
        completeSet(we: we, index: session.setIndex)
    }

    func markSetCompleted(we: WorkoutExercise, index: Int, load: Double, reps: Int) {
        defer { onCheckpoint?() }
        var done = completedSetIndexes[we.id] ?? Set(we.sets.indices.filter { we.sets[$0].isCompleted })
        done.insert(index)
        completedSetIndexes[we.id] = done

        // Persist into workout model
        if var updatedWorkout = workout, let idx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }) {
            var sets = updatedWorkout.exercises[idx].sets
            let currentType = setType(for: we, index: index)
            let logged = ExerciseSet(
                reps: reps,
                weight: load,
                isCompleted: true,
                timestamp: Date(),
                setType: currentType
            )
            if index < sets.count {
                sets[index] = logged
            } else {
                while sets.count < index { sets.append(ExerciseSet(reps: reps, weight: load)) }
                sets.append(logged)
            }
            updatedWorkout.exercises[idx].sets = sets
            betterFit?.updateActiveWorkout(updatedWorkout)
        }

        let total = setCount(for: we)
        let finishedExercise = done.count == total
        let finishedWorkout = finishedExercise && exercises.allSatisfy {
            loggedCount(for: $0) >= setCount(for: $0)
        }
        let milestone: WorkoutCompletion.Milestone = finishedWorkout
            ? .workout
            : (finishedExercise ? .exercise : .set)
        completion = WorkoutCompletion(milestone: milestone, progress: "\(done.count) of \(total) sets")
        WorkoutCompletionAudio.shared.play(milestone)

        // Superset: after logging a set, flip to the partner for the same round
        // before resting (A1 → B1 → rest → A2 → B2 …).
        if let partnerId = supersetPartner(of: we.id),
           let partnerIdx = exercises.firstIndex(where: { $0.id == partnerId })
        {
            let partner = exercises[partnerIdx]
            // Partner still needs this same set index.
            if index < setCount(for: partner), !isSetCompleted(we: partner, index: index) {
                session.exerciseIndex = partnerIdx
                session.setIndex = index
                loadDefaults(for: partner)
                stopRest()
                return
            }
        }

        // Advance to next incomplete set on this exercise, else leave session.setIndex at end.
        if let nextOpen = (0..<setCount(for: we)).first(where: { !isSetCompleted(we: we, index: $0) }) {
            session.setIndex = nextOpen
            loadDefaults(for: we)
        }
        startRest()
    }

    /// Clear (untick) a completed set without removing it from the list.
    func unmarkSet(we: WorkoutExercise, index: Int) {
        defer { onCheckpoint?() }
        var done = completedSetIndexes[we.id] ?? Set(we.sets.indices.filter { we.sets[$0].isCompleted })
        done.remove(index)
        completedSetIndexes[we.id] = done
        completion = nil

        if var updatedWorkout = workout, let idx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }) {
            if updatedWorkout.exercises[idx].sets.indices.contains(index) {
                updatedWorkout.exercises[idx].sets[index].isCompleted = false
            }
            betterFit?.updateActiveWorkout(updatedWorkout)
        }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        // Move the cursor back to this set so the user can re-log it.
        if let current = exercises.firstIndex(where: { $0.id == we.id }) {
            session.exerciseIndex = current
            session.setIndex = index
            loadDefaults(for: we)
        }
    }

    /// Remove the set entirely from this exercise.
    func removeSet(we: WorkoutExercise, index: Int) {
        defer { onCheckpoint?() }
        guard setCount(for: we) > 1, !isSetCompleted(we: we, index: index) else { return }
        commitFocusedField()
        focusedField = nil

        var overrides = session.setOverrides[we.id] ?? defaultSets(for: we)
        guard overrides.indices.contains(index) else { return }
        overrides.remove(at: index)
        session.setOverrides[we.id] = overrides

        let logged = completedSetIndexes[we.id] ?? Set(we.sets.indices.filter { we.sets[$0].isCompleted })
        completedSetIndexes[we.id] = Set(logged.map { $0 > index ? $0 - 1 : $0 })

        if var updatedWorkout = workout, let idx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }) {
            if updatedWorkout.exercises[idx].sets.indices.contains(index) {
                updatedWorkout.exercises[idx].sets.remove(at: index)
            }
            betterFit?.updateActiveWorkout(updatedWorkout)
        }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let next = min(session.setIndex > index ? session.setIndex - 1 : session.setIndex, overrides.count - 1)
        session.setIndex = (next..<overrides.count).first(where: { !isSetCompleted(we: we, index: $0) })
            ?? overrides.indices.first(where: { !isSetCompleted(we: we, index: $0) })
            ?? overrides.count
        loadDefaults(for: we)
    }

    func addSet(to we: WorkoutExercise) {
        defer { onCheckpoint?() }
        let wasComplete = loggedCount(for: we) >= setCount(for: we)
        var overrides = session.setOverrides[we.id] ?? defaultSets(for: we)
        overrides.append((weight, reps))
        session.setOverrides[we.id] = overrides
        if var updatedWorkout = workout, let idx = updatedWorkout.exercises.firstIndex(where: { $0.id == we.id }) {
            updatedWorkout.exercises[idx].sets.append(ExerciseSet(reps: reps, weight: weight))
            betterFit?.updateActiveWorkout(updatedWorkout)
        }
        if wasComplete {
            completion = nil
            session.setIndex = overrides.count - 1
            loadDefaults(for: we)
        }
    }

    func applyCurrentToAll(_ we: WorkoutExercise) {
        // Only unlogged sets from the current set onward.
        let start = (0..<setCount(for: we)).first(where: { !isSetCompleted(we: we, index: $0) }) ?? session.setIndex
        updateSet(we: we, index: start, load: weight, reps: reps, includeFollowing: true)
    }
}

// MARK: - Rounding

/// Rounds to one decimal place. Local helper so `Double` stays untouched.
private func roundedToTenth(_ value: Double) -> Double {
    (value * 10).rounded() / 10
}
