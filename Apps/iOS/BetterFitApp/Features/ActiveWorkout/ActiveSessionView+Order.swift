import BetterFit
import SwiftUI

// MARK: - Session order (all exercises — jump / reorder / superset)

extension ActiveSessionView {

    // MARK: - Order + supersets

    func persistOrder() {
        defer { onCheckpoint?() }
        guard var updatedWorkout = workout else { return }
        let all = updatedWorkout.exercises
        updatedWorkout.exercises = orderedIDs.compactMap { id in all.first(where: { $0.id == id }) }
        // Keep any stragglers
        let missing = all.filter { !orderedIDs.contains($0.id) }
        updatedWorkout.exercises.append(contentsOf: missing)
        betterFit?.updateActiveWorkout(updatedWorkout)
    }

    func moveExercise(from: Int, to: Int) {
        defer { onCheckpoint?() }
        ensureOrderSeeded()
        guard exercises.indices.contains(from),
              to >= 0, to < orderedIDs.count, from != to
        else { return }
        let currentID = current?.id
        let id = orderedIDs.remove(at: from)
        orderedIDs.insert(id, at: to)
        persistOrder()
        if let currentID, let newIdx = orderedIDs.firstIndex(of: currentID) {
            session.exerciseIndex = newIdx
        }
    }

    func ensureOrderSeeded() {
        if orderedIDs.isEmpty {
            orderedIDs = (workout?.exercises ?? []).map(\.id)
        }
        // Sync newly added exercises
        let allIDs = (workout?.exercises ?? []).map(\.id)
        for id in allIDs where !orderedIDs.contains(id) {
            orderedIDs.append(id)
        }
        orderedIDs.removeAll { id in !allIDs.contains(id) }
    }

    func linkSuperset(_ firstIndex: Int, with secondIndex: Int) {
        ensureOrderSeeded()
        guard exercises.indices.contains(firstIndex), exercises.indices.contains(secondIndex) else { return }
        let idA = exercises[firstIndex].id
        let idB = exercises[secondIndex].id
        BFSupersetStore.shared.link(idA, idB)
        supersetGroup = BFSupersetStore.shared.snapshot()
        // Keep partners adjacent in order
        if let ia = orderedIDs.firstIndex(of: idA), let ib = orderedIDs.firstIndex(of: idB), abs(ia - ib) != 1 {
            orderedIDs.remove(at: ib)
            let insertAt = min(orderedIDs.count, ia + 1)
            orderedIDs.insert(idB, at: insertAt)
            persistOrder()
            if let cur = current?.id, let idx = orderedIDs.firstIndex(of: cur) {
                session.exerciseIndex = idx
            }
        }
    }

    func toggleSuperset(withNextOf id: UUID) {
        ensureOrderSeeded()
        if isSuperset(id) {
            unlinkSuperset(id)
            return
        }
        guard let idx = orderedIDs.firstIndex(of: id), idx + 1 < orderedIDs.count else { return }
        linkSuperset(idx, with: idx + 1)
    }

    func unlinkSuperset(_ id: UUID) {
        BFSupersetStore.shared.unlink(id)
        supersetGroup = BFSupersetStore.shared.snapshot()
    }

    // MARK: - Session order section

    @ViewBuilder
    func sessionOrderSection(onEditSets: @escaping (Int) -> Void) -> some View {
        let incomplete = exercises.filter { loggedCount(for: $0) < setCount(for: $0) }.count
        BFSectionRule(label: "Session", trailing: "\(incomplete) left · Swipe to edit")
            .bfLedgerListRow()
            .id("session-exercises")

        ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
            sessionOrderRow(we: exercise, index: index) { onEditSets(index) }
                .bfLedgerListRow()
        }

        BFAddRow { showAddExercise = true }
            .bfLedgerListRow()
    }

    private func sessionOrderRow(we: WorkoutExercise, index: Int, onEditSets: @escaping () -> Void) -> some View {
        let done = loggedCount(for: we)
        let total = setCount(for: we)
        let isCurrent = index == session.exerciseIndex
        let pair = setValues(for: we, index: min(done, max(total - 1, 0)))
        let ssLabel = supersetLabel(for: we.id)

        let row = HStack(spacing: 12) {
            // Superset rail
            ZStack {
                if isSuperset(we.id) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(BFColors.accent)
                        .frame(width: 3)
                }
                Text(String(format: "%02d", index + 1))
                    .font(BFTypography.gutter)
                    .foregroundStyle(
                        isCurrent
                            ? BFColors.accentText(for: colorScheme)
                            : BFColors.textTertiary(for: colorScheme)
                    )
                    .frame(width: 28, alignment: .leading)
            }

            if let thumbnail = ExerciseDemoThumbnail.image(
                for: we.exercise.name, style: exerciseDemoStyle, colorScheme: colorScheme
            ) {
                BFLedgerThumbnail(image: thumbnail)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(we.exercise.name)
                        .font(BFTypography.bodyEmphasis)
                        .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    if let ssLabel {
                        Text(ssLabel)
                            .font(BFTypography.captionEmphasis)
                            .foregroundStyle(BFColors.accentInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(BFColors.accent))
                    }
                }
                Text(
                    done >= total
                        ? "Done · \(total) sets"
                        : "\(done)/\(total) · \(displayLoad(pair.load)) \(weightUnit.rawValue) × \(pair.reps)"
                )
                .font(BFTypography.footnote)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }

            Spacer(minLength: 0)

            sessionOrderTrailing(isCurrent: isCurrent, done: done, total: total)
        }
        .padding(.vertical, 12)
        .opacity(done >= total && !isCurrent ? 0.55 : 1)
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
        .contentShape(Rectangle())

        return Button { jumpTo(index) } label: { row }
            .buttonStyle(.plain)
            .accessibilityLabel(we.exercise.name)
            .accessibilityValue("\(done) of \(total) sets logged")
            .accessibilityIdentifier("session-exercise-\(index)")
            .swipeActions(edge: .leading) {
                Button(action: onEditSets) {
                    Label("Edit sets", systemImage: "pencil")
                }
                .tint(BFColors.textSecondary(for: .light))
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if done == 0 {
                    Button(role: .destructive) { removeExercise(we) } label: {
                        Label("Remove exercise", systemImage: "trash")
                    }
                    .tint(BFColors.surfaceRaised(for: .dark))
                    Button {
                        replacementID = we.id
                        showAddExercise = true
                    } label: {
                        Label("Swap exercise", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .tint(BFColors.textSecondary(for: .light))
                }
            }
            .contextMenu { sessionOrderContextMenu(we: we, index: index, isCurrent: isCurrent) }
    }

    @ViewBuilder
    private func sessionOrderTrailing(isCurrent: Bool, done: Int, total: Int) -> some View {
        if done >= total {
            Image(systemName: "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(BFColors.accentInk, BFColors.workoutSuccess)
        } else if isCurrent {
            Text("Now")
                .font(BFTypography.captionEmphasis)
                .foregroundStyle(BFColors.accentText(for: colorScheme))
        } else {
            Image(systemName: "play.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(BFColors.accentText(for: colorScheme))
        }
    }

    @ViewBuilder
    private func sessionOrderContextMenu(we: WorkoutExercise, index: Int, isCurrent: Bool) -> some View {
        if index > 0 {
            Button {
                moveExercise(from: index, to: index - 1)
            } label: {
                Label("Move up", systemImage: "arrow.up")
            }
        }
        if index < exercises.count - 1 {
            Button {
                moveExercise(from: index, to: index + 1)
            } label: {
                Label("Move down", systemImage: "arrow.down")
            }
            Button {
                linkSuperset(index, with: index + 1)
            } label: {
                Label("Superset with next", systemImage: "link")
            }
        }
        if isSuperset(we.id) {
            Button(role: .destructive) {
                unlinkSuperset(we.id)
            } label: {
                Label("Break superset", systemImage: "link.badge.plus")
            }
        }
        if !isCurrent {
            Button {
                jumpTo(index)
            } label: {
                Label("Train now", systemImage: "play.fill")
            }
        }
    }
}
