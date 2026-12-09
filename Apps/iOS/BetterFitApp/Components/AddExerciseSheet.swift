import BetterFit
import SwiftUI

// MARK: - Add Exercise Sheet

/// A sheet for adding a new exercise to a workout
struct AddExerciseSheet: View {
    @Environment(\.colorScheme) var colorScheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue
    let theme: AppTheme
    var isReplacing = false
    let onAdd: (PlannedExercise) -> Void

    @State private var searchText = ""
    @State private var selectedExercise: ExerciseTemplate?
    @State private var sets: Int = 4
    @State private var reps: String = "10"
    @State private var targetWeight: String = ""

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                BFColors.backgroundElevated(for: colorScheme).ignoresSafeArea()

                VStack(spacing: 0) {
                    if selectedExercise == nil {
                        exerciseListView
                    } else {
                        exerciseConfigView
                    }
                }
            }
            .navigationTitle(selectedExercise == nil ? actionTitle : "Configure exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .searchableIfNeeded(
                text: $searchText,
                isSearchable: selectedExercise == nil
            )
        }
    }

    // MARK: - Exercise List View

    private var exerciseListView: some View {
        List {
            ForEach(ExerciseTemplateCategory.allCases, id: \.self) { category in
                let exercises = filteredExercises(for: category)
                if !exercises.isEmpty {
                    Section(header: Text(category.rawValue).foregroundStyle(BFColors.textSecondary(for: colorScheme))) {
                        ForEach(exercises) { exercise in
                            exerciseRow(exercise)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func exerciseRow(_ exercise: ExerciseTemplate) -> some View {
        Button {
            withAnimation(.spring(response: 0.3)) {
                selectedExercise = exercise
            }
        } label: {
            BFLedgerRow(
                systemImage: categoryIcon(for: exercise.category),
                title: exercise.name,
                meta: exercise.subtitle
            ) {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    // MARK: - Exercise Config View

    private var exerciseConfigView: some View {
        VStack(spacing: 0) {
            // Back button
            HStack {
                Button {
                    withAnimation(.spring(response: 0.3)) {
                        selectedExercise = nil
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(theme.accent)
                }

                Spacer()
            }
            .padding(.horizontal)
            .padding(.top)

            ScrollView {
                if let exercise = selectedExercise {
                    VStack(spacing: 24) {
                        // Exercise header
                        VStack(spacing: 8) {
                            Image(systemName: categoryIcon(for: exercise.category))
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(BFColors.accentText(for: colorScheme))
                                .frame(width: 64, height: 64)
                                .background {
                                    RoundedRectangle(cornerRadius: BFRadius.card)
                                        .fill(BFColors.surfaceRaised(for: colorScheme))
                                }
                                .accessibilityHidden(true)

                            Text(exercise.name)
                                .font(.title2.weight(.bold))

                            Text(exercise.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                        }
                        .padding(.bottom)

                        // Configuration
                        VStack(spacing: 20) {
                            setsSection
                            repsSection
                            weightSection
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
            }

            // Add button
            Button {
                addExercise()
            } label: {
                HStack {
                    Image(systemName: "plus.circle.fill")
                    Text(actionTitle)
                }
            }
            .buttonStyle(.bfPrimary)
            .padding(.horizontal)
            .padding(.bottom)
        }
    }

    // MARK: - Configuration Sections

    private var setsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sets")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))

            HStack(spacing: 16) {
                Button {
                    if sets > 1 { sets -= 1 }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(sets > 1 ? theme.accent : BFColors.textTertiary(for: colorScheme))
                }
                .disabled(sets <= 1)

                Text("\(sets)")
                    .font(.title.weight(.bold))
                    .monospacedDigit()
                    .frame(minWidth: 40)

                Button {
                    if sets < 10 { sets += 1 }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(sets < 10 ? theme.accent : BFColors.textTertiary(for: colorScheme))
                }
                .disabled(sets >= 10)

                Spacer()
            }
        }
        .padding()
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BFColors.surface(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                }
        }
    }

    private var repsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Reps")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))

            TextField("e.g., 8-10", text: $reps)
                .font(.title3.weight(.semibold))
                .keyboardType(.numbersAndPunctuation)
                .padding()
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BFColors.surfaceRaised(for: colorScheme)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BFColors.border(for: colorScheme), lineWidth: 1))
        }
        .padding()
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BFColors.surface(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                }
        }
    }

    private var weightSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Target weight (\(weightUnitRaw), optional)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))

            TextField("0", text: $targetWeight)
                .font(.title3.weight(.semibold))
                .keyboardType(.numbersAndPunctuation)
                .padding()
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BFColors.surfaceRaised(for: colorScheme)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(BFColors.border(for: colorScheme), lineWidth: 1))
        }
        .padding()
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(BFColors.surface(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                }
        }
    }

    // MARK: - Actions

    private func addExercise() {
        guard let exercise = selectedExercise else { return }

        // Map template category to exercise category
        let category: ExerciseCategory = {
            switch exercise.category {
            case .chest: return .push
            case .back: return .pull
            case .shoulders: return .push
            case .arms: return .pull
            case .legs: return .legs
            case .core: return .core
            }
        }()

        let planned = PlannedExercise(
            name: exercise.name,
            category: category,
            sets: sets,
            reps: reps,
            targetWeight: targetWeight.isEmpty ? nil : "\(targetWeight) \(weightUnitRaw)",
            muscleGroups: [exercise.category.rawValue]
        )

        onAdd(planned)
        dismiss()
    }

    // MARK: - Helpers

    private var actionTitle: String {
        isReplacing ? "Swap exercise" : "Add exercise"
    }

    private func filteredExercises(for category: ExerciseTemplateCategory) -> [ExerciseTemplate] {
        let exercises = ExerciseTemplate.templates(for: category)
        if searchText.isEmpty {
            return exercises
        }
        return exercises.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.subtitle.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func categoryIcon(for category: ExerciseTemplateCategory) -> String {
        switch category {
        case .chest: return "arrow.up"
        case .back: return "arrow.down"
        case .shoulders: return "figure.arms.open"
        case .arms: return "figure.strengthtraining.traditional"
        case .legs: return "figure.walk"
        case .core: return "circle.circle"
        }
    }
}

// MARK: - Conditional Searchable

private extension View {
    /// Only applies `.searchable` when the exercise list is shown —
    /// keeps the Configure view free of the always-visible search bar.
    @ViewBuilder
    func searchableIfNeeded(text: Binding<String>, isSearchable: Bool) -> some View {
        if isSearchable {
            self.searchable(
                text: text,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search exercises"
            )
        } else {
            self
        }
    }
}

// MARK: - Preview

#Preview {
    AddExerciseSheet(theme: .fitbod) { exercise in
        print("Added: \(exercise.name)")
    }
}
