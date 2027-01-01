import BetterFit
import SwiftUI

struct OnboardingView: View {
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @AppStorage(ExerciseDemoStyle.storageKey) var exerciseDemoStyle = ExerciseDemoStyle.ink

    @State var path: [OnboardingStep] = []
    @State var setup = TrainingSetup()
    let existingGym: GymProfile
    @State var skipGym = false
    @State var gym: GymProfile
    @State var unit: WeightUnitSetting
    @State var hasManuallySelectedSplit = false
    @State var showEquipmentGuardNotice = false

    let onSignIn: (() -> Void)?
    let onFinish: (TrainingSetup, WeightUnitSetting, GymProfile?) -> Void

    enum OnboardingStep: Int, Hashable, CaseIterable {
        case goal = 1
        case routine = 2
        case gym = 3
        case review = 4

        static let totalSteps = 4

        var next: OnboardingStep? {
            OnboardingStep(rawValue: rawValue + 1)
        }
    }

    init(
        gym: GymProfile,
        unit: WeightUnitSetting?,
        onSignIn: (() -> Void)?,
        onFinish: @escaping (TrainingSetup, WeightUnitSetting, GymProfile?) -> Void
    ) {
        var initialGym = gym
        initialGym.equipment = TrainingSetupPreferences.sanitizedEquipment(gym.equipment)
        existingGym = initialGym
        _gym = State(initialValue: initialGym)
        _unit = State(initialValue: unit ?? .lbs)
        self.onSignIn = onSignIn
        self.onFinish = onFinish
    }

    var body: some View {
        NavigationStack(path: $path) {
            welcomeScreen
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: OnboardingStep.self) { step in
                    stepScreen(for: step)
                }
        }
        .tint(BFColors.accentText(for: scheme))
    }

    // MARK: - Step Routing

    @ViewBuilder
    private func stepScreen(for step: OnboardingStep) -> some View {
        Group {
            switch step {
            case .goal:
                goalStep
            case .routine:
                routineStep
            case .gym:
                gymStep
            case .review:
                reviewStep
            }
        }
        .bfPageBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                OnboardingProgressPill(
                    currentStep: step.rawValue,
                    totalSteps: OnboardingStep.totalSteps
                )
            }
        }
    }

    // MARK: - Navigation & Mutations

    func advance(to step: OnboardingStep) {
        path.append(step)
    }

    func updateDaysPerWeek(_ newValue: Int) {
        let clamped = TrainingSetupPreferences.clampedDays(newValue)
        setup.daysPerWeek = clamped
        if !hasManuallySelectedSplit {
            setup.split = TrainingSplit.recommended(forDaysPerWeek: clamped)
        }
    }

    func selectSplit(_ split: TrainingSplit) {
        hasManuallySelectedSplit = true
        setup.split = split
    }

    func applyPreset(_ preset: OnboardingEquipmentPreset) {
        showEquipmentGuardNotice = false
        gym.equipment = preset.equipment
    }

    func toggleEquipment(_ item: Equipment) {
        if gym.equipment.contains(item) {
            if gym.equipment.count <= 1 {
                showEquipmentGuardNotice = true
                return
            }
            gym.equipment.remove(item)
            showEquipmentGuardNotice = false
        } else {
            gym.equipment.insert(item)
            showEquipmentGuardNotice = false
        }
    }

    func finishReview() {
        guard !skipGym else { return onFinish(setup, unit, nil) }
        var finalGym = gym
        let trimmed = gym.name.trimmingCharacters(in: .whitespacesAndNewlines)
        finalGym.name = trimmed.isEmpty ? GymProfileSet.defaultProfileName : trimmed
        finalGym.equipment = TrainingSetupPreferences.sanitizedEquipment(gym.equipment)
        onFinish(setup, unit, finalGym)
    }

    func reviewPlan(skippingGym: Bool) {
        skipGym = skippingGym
        advance(to: .review)
    }

    // MARK: - Derived Preview

    var previewGym: GymProfile { skipGym ? existingGym : gym }

    var previewEquipment: Set<Equipment> {
        TrainingSetupPreferences.sanitizedEquipment(previewGym.equipment)
    }

    var firstWorkoutExercises: [PlannedExercise] {
        setup.exercises(for: setup.firstWorkoutType, equipment: previewEquipment)
    }
}

#Preview {
    OnboardingView(
        gym: GymProfile(name: GymProfileSet.defaultProfileName),
        unit: .lbs,
        onSignIn: {},
        onFinish: { _, _, _ in }
    )
    .preferredColorScheme(.dark)
}
