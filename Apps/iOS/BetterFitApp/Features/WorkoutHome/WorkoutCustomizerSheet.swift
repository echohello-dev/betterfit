import BetterFit
import SwiftUI

// MARK: - Workout Customizer Sheet

/// Ledger-styled sheet to generate a workout by target muscles, duration,
/// goal, and toggles, with a live preview and a shuffle/regenerate action.
struct WorkoutCustomizerSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let betterFit: BetterFit
    let availableEquipment: Set<Equipment>
    let initialDuration: Int
    let onApply: (GeneratedWorkoutPlan) -> Void

    @State private var selectedRegions: Set<BodyRegion> = []
    @State private var durationMinutes: Int
    @State private var goal: FitnessGoal = .hypertrophy
    @State private var experience: TrainingExperience = .intermediate
    @State private var includeWarmup = true
    @State private var includeCooldown = true
    @State private var enableSupersets = false
    @State private var excludedNames: Set<String> = []
    @State private var plan: GeneratedWorkoutPlan?

    private let generator = SmartWorkoutGenerator()
    private let durations = [15, 30, 45, 60, 75, 90]
    private let regionOrder: [BodyRegion] = [.chest, .back, .shoulders, .arms, .core, .legs]

    init(
        betterFit: BetterFit,
        availableEquipment: Set<Equipment>,
        initialDuration: Int,
        onApply: @escaping (GeneratedWorkoutPlan) -> Void
    ) {
        self.betterFit = betterFit
        self.availableEquipment = availableEquipment
        self.initialDuration = initialDuration
        self.onApply = onApply
        _durationMinutes = State(initialValue: initialDuration)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BFSpacing.xl) {
                    freshMusclesButton
                    regionChips
                    durationSelector
                    goalAndExperience
                    toggles
                    preview
                }
                .padding(BFSpacing.pageHorizontal)
                .padding(.bottom, BFSpacing.xxl)
            }
            .background(BFColors.background(for: colorScheme))
            .navigationTitle("Customize workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("customizer-sheet")
        .onAppear { regenerate(excludingCurrent: false) }
        .onChange(of: selectedRegions) { regenerate(excludingCurrent: false) }
        .onChange(of: durationMinutes) { regenerate(excludingCurrent: false) }
        .onChange(of: goal) { regenerate(excludingCurrent: false) }
        .onChange(of: experience) { regenerate(excludingCurrent: false) }
        .onChange(of: includeWarmup) { regenerate(excludingCurrent: false) }
        .onChange(of: includeCooldown) { regenerate(excludingCurrent: false) }
        .onChange(of: enableSupersets) { regenerate(excludingCurrent: false) }
    }

    // MARK: - Fresh Muscles & Regions

    private var freshMusclesButton: some View {
        Button("Fresh Muscles") {
            selectedRegions = []
            regenerate(excludingCurrent: false)
        }
        .font(BFTypography.subheadlineEmphasis)
        .foregroundStyle(BFColors.identityInk)
        .padding(.horizontal, BFSpacing.md)
        .padding(.vertical, BFSpacing.sm)
        .background(BFColors.accent, in: RoundedRectangle(cornerRadius: BFRadius.pill))
        .accessibilityIdentifier("customizer-fresh-muscles")
    }

    private var regionChips: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            Text("Target muscles")
                .font(BFTypography.eyebrow)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: BFSpacing.sm) {
                ForEach(regionOrder, id: \.self) { region in
                    regionChip(region)
                }
            }
        }
    }

    private func regionChip(_ region: BodyRegion) -> some View {
        let isSelected = selectedRegions.contains(region)
        let percent = Int(betterFit.bodyMapManager.readinessPercentage(for: region).rounded())
        return Button {
            if isSelected { selectedRegions.remove(region) } else { selectedRegions.insert(region) }
        } label: {
            VStack(spacing: 2) {
                Text(regionName(region))
                    .font(BFTypography.captionEmphasis)
                Text("\(percent)%")
                    .font(BFTypography.caption)
            }
            .foregroundStyle(isSelected ? BFColors.identityInk : BFColors.textPrimary(for: colorScheme))
            .frame(maxWidth: .infinity)
            .padding(.vertical, BFSpacing.sm)
            .background(
                isSelected ? BFColors.accent : BFColors.surfaceRaised(for: colorScheme),
                in: RoundedRectangle(cornerRadius: BFRadius.medium)
            )
        }
        .accessibilityIdentifier("customizer-region-\(region.rawValue)")
    }

    // MARK: - Duration / Goal / Experience

    private var durationSelector: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            Text("Duration")
                .font(BFTypography.eyebrow)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            HStack(spacing: BFSpacing.sm) {
                ForEach(durations, id: \.self) { minutes in
                    Button("\(minutes)") { durationMinutes = minutes }
                        .font(BFTypography.captionEmphasis)
                        .foregroundStyle(
                            durationMinutes == minutes
                                ? BFColors.identityInk
                                : BFColors.textPrimary(for: colorScheme)
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, BFSpacing.sm)
                        .background(
                            durationMinutes == minutes
                                ? BFColors.accent
                                : BFColors.surfaceRaised(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: BFRadius.medium)
                        )
                        .accessibilityIdentifier("customizer-duration-\(minutes)")
                }
            }
        }
    }

    private var goalAndExperience: some View {
        VStack(alignment: .leading, spacing: BFSpacing.md) {
            Picker("Goal", selection: $goal) {
                ForEach(FitnessGoal.allCases, id: \.self) { value in
                    Text(value.onboardingTitle).tag(value)
                }
            }
            Picker("Experience", selection: $experience) {
                ForEach(TrainingExperience.allCases) { value in
                    Text(value.title).tag(value)
                }
            }
        }
        .pickerStyle(.menu)
        .font(BFTypography.subheadline)
    }

    // MARK: - Toggles

    private var toggles: some View {
        VStack(spacing: BFSpacing.sm) {
            Toggle("Warm-up", isOn: $includeWarmup)
            Toggle("Cooldown", isOn: $includeCooldown)
            Toggle("Supersets", isOn: $enableSupersets)
                .accessibilityIdentifier("customizer-supersets-toggle")
        }
        .font(BFTypography.subheadline)
        .tint(BFColors.accent)
    }

    // MARK: - Preview

    private var preview: some View {
        VStack(alignment: .leading, spacing: BFSpacing.md) {
            if let plan {
                Text(plan.title)
                    .font(BFTypography.title2)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                Text("\(plan.exercises.count) exercises · ~\(plan.estimatedDurationMinutes) min")
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                ForEach(plan.exercises) { workoutExercise in
                    HStack {
                        Text(workoutExercise.exercise.name)
                            .font(BFTypography.subheadline)
                        Spacer()
                        Text("\(workoutExercise.sets.count) sets")
                            .font(BFTypography.caption)
                            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    }
                }
            }

            Button("Regenerate") { regenerate(excludingCurrent: true) }
                .font(BFTypography.subheadlineEmphasis)
                .foregroundStyle(BFColors.accentText(for: colorScheme))
                .accessibilityIdentifier("customizer-regenerate")

            Button {
                if let plan {
                    onApply(plan)
                    dismiss()
                }
            } label: {
                Text("Use this workout")
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.identityInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: BFControlSize.buttonLarge)
                    .background(BFColors.accent, in: RoundedRectangle(cornerRadius: BFRadius.button))
            }
            .accessibilityIdentifier("customizer-apply")
        }
    }

    // MARK: - Generation

    private func regenerate(excludingCurrent: Bool) {
        if excludingCurrent, let plan {
            excludedNames = Set(plan.exercises.map { $0.exercise.name })
        } else if !excludingCurrent {
            excludedNames = []
        }
        let store = ExercisePreferenceStore()
        let request = WorkoutGenerationRequest(
            targetRegions: selectedRegions,
            durationMinutes: durationMinutes,
            goal: goal,
            experience: experience,
            availableEquipment: availableEquipment,
            includeWarmup: includeWarmup,
            includeCooldown: includeCooldown,
            enableSupersets: enableSupersets,
            preferences: store.allPreferences(),
            excludeExerciseNames: excludedNames
        )
        plan = generator.generate(request, bodyMapManager: betterFit.bodyMapManager)
    }

    private func regionName(_ region: BodyRegion) -> String {
        switch region {
        case .chest: return "Chest"
        case .back: return "Back"
        case .shoulders: return "Shoulders"
        case .arms: return "Arms"
        case .core: return "Core"
        case .legs: return "Legs"
        case .other: return "Other"
        }
    }
}
