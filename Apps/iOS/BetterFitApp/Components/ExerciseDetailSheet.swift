import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - Exercise Detail Sheet
//
// Plan-mode editor for a single exercise. Lists each set as its own row with
// editable kg + reps. Users can add or remove set rows from the bottom.

struct ExerciseDetailSheet: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let exercise: PlannedExercise
    let theme: AppTheme
    let onDelete: () -> Void
    let onReplace: () -> Void
    let onSuperset: () -> Void
    let onUpdate: (PlannedExercise) -> Void

    @AppStorage(WeightUnitSetting.storageKey) private var weightUnit: String = WeightUnitSetting.lbs
        .rawValue

    @State private var setRows: [PlannedSet] = []
    @State private var showsCompactTitle = false
    /// Draft text for the in-progress field (so empty reps don't auto-become 0).
    @State private var rowLoadDraft: [Int: String] = [:]
    @State private var rowRepsDraft: [Int: String] = [:]
    @FocusState private var focusedRow: RowField?

    private enum RowField: Hashable {
        case load(Int)
        case reps(Int)
    }

    @Environment(\.dismiss) var dismiss

    init(
        exercise: PlannedExercise,
        theme: AppTheme,
        onDelete: @escaping () -> Void,
        onReplace: @escaping () -> Void,
        onSuperset: @escaping () -> Void,
        onUpdate: @escaping (PlannedExercise) -> Void
    ) {
        self.exercise = exercise
        self.theme = theme
        self.onDelete = onDelete
        self.onReplace = onReplace
        self.onSuperset = onSuperset
        self.onUpdate = onUpdate
        let preference = UserDefaults.standard.string(forKey: WeightUnitSetting.storageKey)
        let unit = preference.flatMap(WeightUnitSetting.init(rawValue:)) ?? .lbs
        _setRows = State(initialValue: exercise.resolvedSets().map {
            PlannedSet(load: unit.convert($0.load, from: exercise.plannedWeightUnit), reps: $0.reps)
        })
    }

    private var currentUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnit) ?? .lbs
    }

    private func recommendationLabel(for preference: ExerciseRecommendationPreference) -> String {
        switch preference {
        case .normal: return "Normal"
        case .recommendMore: return "Recommend more"
        case .recommendLess: return "Recommend less"
        case .neverRecommend: return "Never recommend"
        }
    }

    var body: some View {
        let hasDemo = ExerciseDemoView.hasDemo(for: exercise.displayName)
        List {
            if hasDemo {
                ExerciseDemoView(exerciseName: exercise.displayName, fillsWidth: true)
                    .bfLedgerListRow(inset: 0)
            }

            exerciseHeader
                .padding(.vertical, BFSpacing.lg)
                .bfLedgerListRow()
                .accessibilityIdentifier("planned-exercise-title")
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 48 } action: { compact in
                    withAnimation(.easeOut(duration: 0.18)) { showsCompactTitle = compact }
                }

            setEditorHeader
                .bfLedgerListRow()
            ForEach(Array(setRows.enumerated()), id: \.offset) { index, row in
                setEditorRow(index: index, row: row)
                    .bfLedgerListRow()
            }
        }
        .bfLedgerList()
        .bfPageBackground()
        .presentationDragIndicator(.visible)
        .overlay(alignment: .top) {
            if showsCompactTitle {
                compactExerciseTitle
                    .padding(.top, BFSpacing.sm)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            editingBar
        }
    }

    // MARK: - Editing controls

    private var compactExerciseTitle: some View {
        let title = Text(exercise.displayName)
            .font(BFTypography.subheadlineEmphasis)
            .lineLimit(1)
            .padding(.horizontal, BFSpacing.lg)
            .padding(.vertical, BFSpacing.sm)

        return title.bfLiquidGlass(in: Capsule(), enabled: !reduceTransparency) { content in
            content.background(BFColors.backgroundElevated(for: colorScheme), in: .capsule)
        }
    }

    private var editingBar: some View {
        HStack(spacing: BFSpacing.sm) {
            if focusedRow == nil {
                editingMenu
            }

            Button { dismiss() } label: {
                Text("Cancel")
                    .frame(minWidth: 76, minHeight: BFControlSize.minTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(BFGhostButtonStyle(color: BFColors.textPrimary(for: colorScheme)))

            Button("Save", action: saveChanges)
                .buttonStyle(.bfPrimary)
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.vertical, BFSpacing.sm)
        .background {
            BFColors.backgroundElevated(for: colorScheme)
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BFColors.separator(for: colorScheme))
                .frame(height: 1)
        }
    }

    private var editingMenu: some View {
        Menu {
            Button("Add set", systemImage: "plus", action: addSet)
            Button("Remove set", systemImage: "minus", role: .destructive) {
                removeSet(at: setRows.count - 1)
            }
            .disabled(setRows.count <= 1)

            Divider()
            Menu("Recommendation", systemImage: "sparkles") {
                let store = ExercisePreferenceStore()
                let currentPref = store.preference(for: exercise.displayName)
                ForEach(ExerciseRecommendationPreference.allCases, id: \.self) { pref in
                    Button {
                        store.setPreference(pref, for: exercise.displayName)
                    } label: {
                        Label(
                            recommendationLabel(for: pref),
                            systemImage: currentPref == pref ? "checkmark" : "circle"
                        )
                    }
                }
            }
            Divider()
            exerciseActions
        } label: {
            Image(systemName: "ellipsis")
                .font(BFTypography.headline)
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                .frame(width: BFControlSize.minTapTarget, height: BFControlSize.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Exercise options")
        .accessibilityIdentifier("planned-exercise-options")
    }

    // MARK: - Set editor

    private var setEditorHeader: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sets")
                    .font(BFTypography.headline)
                Spacer()
                Text("Tap a value to edit")
                    .font(BFTypography.caption)
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            }

            HStack(spacing: BFSpacing.sm) {
                Text("#").frame(width: 24, alignment: .leading)
                Text(currentUnit.rawValue.uppercased())
                    .frame(maxWidth: .infinity)
                Text("REPS")
                    .frame(maxWidth: .infinity)
            }
            .font(BFTypography.captionEmphasis)
            .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            .padding(.horizontal, BFSpacing.md)
            .padding(.vertical, BFSpacing.xs)
        }
        .padding(.bottom, BFSpacing.xs)
    }

    private func setEditorRow(index: Int, row: PlannedSet) -> some View {
        HStack(spacing: 8) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                .frame(width: 24, alignment: .leading)

            setEditorField(.load(index), index: index, row: row)
            setEditorField(.reps(index), index: index, row: row)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(BFColors.separator(for: colorScheme))
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("planned-set-\(index)")
        .swipeActions(edge: .leading) {
            Button {
                focusedRow = .load(index)
            } label: {
                Label("Edit set", systemImage: "pencil")
            }
            .tint(BFColors.textSecondary(for: .light))
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if setRows.count > 1 {
                Button(role: .destructive) {
                    removeSet(at: index)
                } label: {
                    Label("Remove set", systemImage: "trash")
                }
                .tint(BFColors.surfaceRaised(for: .dark))
                .accessibilityIdentifier("planned-remove-set-\(index)")
            }
        }
    }

    private func setEditorField(_ field: RowField, index: Int, row: PlannedSet) -> some View {
        let isLoad = field == .load(index)
        let text = isLoad ? loadDraftBinding(for: index, fallback: row.load)
            : repsDraftBinding(for: index, fallback: row.reps)
        let commit = isLoad ? { commitLoad(index) } : { commitReps(index) }

        return HStack(spacing: 2) {
            TextField("0", text: text)
                .accessibilityIdentifier(isLoad ? "planned-set-load-\(index)" : "planned-set-reps-\(index)")
                .keyboardType(isLoad ? .decimalPad : .numberPad)
                .font(.system(size: 17, weight: .bold).monospacedDigit())
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .focused($focusedRow, equals: field)
                .onSubmit(commit)
                .onChange(of: focusedRow) { old, _ in
                    if old == field { commit() }
                }
            Text(isLoad ? currentUnit.rawValue : "reps")
                .font(.caption.weight(.semibold))
                .foregroundStyle(BFColors.textTertiary(for: colorScheme))
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .background(BFColors.surfaceRaised(for: colorScheme), in: .rect(cornerRadius: BFRadius.small))
        .overlay {
            RoundedRectangle(cornerRadius: BFRadius.small)
                .stroke(
                    focusedRow == field ? BFColors.accent : BFColors.border(for: colorScheme),
                    lineWidth: focusedRow == field ? 1.5 : 1
                )
        }
    }

    // MARK: - Mutations

    private func addSet() {
        let last = setRows.last ?? PlannedSet()
        setRows.append(PlannedSet(load: last.load, reps: last.reps))
    }

    private func removeSet(at index: Int) {
        guard setRows.count > 1 else { return }
        for row in setRows.indices {
            commitLoad(row)
            commitReps(row)
        }
        focusedRow = nil
        rowLoadDraft.removeAll()
        rowRepsDraft.removeAll()
        setRows.remove(at: index)
    }

    private func loadDraftBinding(for index: Int, fallback: Double) -> Binding<String> {
        Binding(
            get: { rowLoadDraft[index] ?? (fallback > 0 ? formatWeight(fallback) : "") },
            set: { rowLoadDraft[index] = $0 }
        )
    }

    private func repsDraftBinding(for index: Int, fallback: Int) -> Binding<String> {
        Binding(
            get: { rowRepsDraft[index] ?? "\(max(1, fallback))" },
            set: { rowRepsDraft[index] = $0 }
        )
    }

    private func commitLoad(_ index: Int) {
        guard setRows.indices.contains(index), let raw = rowLoadDraft[index] else { return }
        let cleaned = raw.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }
        guard let value = Double(cleaned), value.isFinite, value > 0 else {
            setRows[index].load = 0
            rowLoadDraft[index] = ""
            return
        }
        setRows[index].load = value
        rowLoadDraft[index] = formatWeight(value)
    }

    private func commitReps(_ index: Int) {
        guard setRows.indices.contains(index), let raw = rowRepsDraft[index] else { return }
        let digits = raw.filter { $0.isNumber }
        let value = Int(digits.prefix(4)) ?? setRows[index].reps
        let stored = max(1, value)
        setRows[index].reps = stored
        rowRepsDraft[index] = "\(stored)"
    }

    private func formatWeight(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(value))
            : String(format: "%.1f", value)
    }

    // MARK: - Save

    private func saveChanges() {
        // Flush all in-progress drafts so nothing is lost on dismiss.
        for index in 0..<setRows.count { commitLoad(index); commitReps(index) }
        let reps = setRows.first?.reps ?? exercise.repsValue
        let weight = setRows.first(where: { $0.load > 0 })?.load ?? 0
        let updated = PlannedExercise(
            id: exercise.id,
            name: exercise.name,
            category: exercise.category,
            sets: setRows.count,
            reps: "\(max(1, reps))",
            targetWeight: weight > 0 ? "\(formatWeight(weight)) \(currentUnit.rawValue)" : nil,
            individualSets: setRows,
            muscleGroups: exercise.muscleGroups,
            equipmentRequired: exercise.equipmentRequired
        )
        onUpdate(updated)
        dismiss()
    }
}

#Preview {
    ExerciseDetailSheet(
        exercise: PlannedExercise(
            name: "Bench Press",
            category: .push,
            sets: 4,
            reps: "8-12",
            targetWeight: "135 lbs",
            muscleGroups: ["Chest", "Triceps"]
        ),
        theme: .fitbod,
        onDelete: {},
        onReplace: {},
        onSuperset: {},
        onUpdate: { _ in }
    )
}
