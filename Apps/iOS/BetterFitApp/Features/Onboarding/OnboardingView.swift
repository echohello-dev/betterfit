import BetterFit
import SwiftUI

struct OnboardingView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var step = Step.welcome
    @State private var setup = TrainingSetup()
    @State private var gym: GymProfile
    @State private var unit: WeightUnitSetting
    let onSignIn: (() -> Void)?
    let onFinish: (TrainingSetup, WeightUnitSetting, GymProfile?) -> Void

    private enum Step {
        case welcome, training, gym
    }

    init(
        gym: GymProfile,
        unit: WeightUnitSetting?,
        onSignIn: (() -> Void)?,
        onFinish: @escaping (TrainingSetup, WeightUnitSetting, GymProfile?) -> Void
    ) {
        _gym = State(initialValue: gym)
        _unit = State(initialValue: unit ?? .lbs)
        self.onSignIn = onSignIn
        self.onFinish = onFinish
    }

    var body: some View {
        NavigationStack {
            Group {
                if step == .training {
                    trainingStep
                } else {
                    ScrollView {
                        if step == .gym {
                            gymStep
                        } else {
                            welcome
                        }
                    }
                    .padding(.horizontal, BFSpacing.pageHorizontal)
                }
            }
            .bfPageBackground()
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                footer
                    .padding(BFSpacing.pageHorizontal)
                    .background(BFColors.background(for: scheme))
            }
        }
    }

    // MARK: - Welcome

    private var welcome: some View {
        VStack(alignment: .leading, spacing: BFSpacing.xxl) {
            Image("IconLettermark")
                .resizable()
                .scaledToFit()
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: BFRadius.card))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: BFSpacing.md) {
                Text("Train with direction")
                    .font(BFTypography.largeTitle)
                    .tracking(BFTypography.displayTracking)
                    .accessibilityAddTraits(.isHeader)
                Text("Plan your session, log each set and see how you recover.")
                    .font(BFTypography.body)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, BFSpacing.xxxl * 2)
    }

    // MARK: - Training

    private var trainingStep: some View {
        VStack(alignment: .leading, spacing: BFSpacing.lg) {
            VStack(alignment: .leading, spacing: BFSpacing.lg) {
                BFIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") {
                    step = .welcome
                }
                Text("Make a training plan")
                    .font(BFTypography.largeTitle)
                    .tracking(BFTypography.displayTracking)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.lg)

            Form {
                Picker("Goal", selection: $setup.goal) {
                    Text("General fitness").tag(TrainingGoal.generalFitness)
                    Text("Build strength").tag(TrainingGoal.strength)
                    Text("Build muscle").tag(TrainingGoal.hypertrophy)
                    Text("Improve endurance").tag(TrainingGoal.endurance)
                }
                Toggle("New to strength training", isOn: $setup.isNewToTraining)
                Stepper("\(setup.daysPerWeek) days per week", value: $setup.daysPerWeek, in: 1...7)
                Picker("Training split", selection: $setup.split) {
                    ForEach(TrainingSetup.Split.allCases, id: \.self) { split in
                        Text(split.rawValue).tag(split)
                    }
                }
                Picker("Weight unit", selection: $unit) {
                    ForEach(WeightUnitSetting.allCases) { unit in
                        Text(unit.rawValue).tag(unit)
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    // MARK: - Gym

    private var gymStep: some View {
        VStack(alignment: .leading, spacing: BFSpacing.lg) {
            BFIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") {
                step = .training
            }
            Text("Set up your gym")
                .font(BFTypography.largeTitle)
                .tracking(BFTypography.displayTracking)
                .accessibilityAddTraits(.isHeader)
            Text("Select what you have available. You can change this on Plan.")
                .font(BFTypography.body)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
            TextField("Location name", text: $gym.name)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Location name")
            Button("Bodyweight only") { gym.equipment = [.bodyweight] }
                .buttonStyle(.bfSecondary)

            VStack(spacing: 0) {
                ForEach(Equipment.allCases, id: \.self) { item in
                    GymEquipmentRow(equipment: item, isAvailable: gym.equipment.contains(item)) {
                        if gym.equipment.contains(item) {
                            gym.equipment.remove(item)
                        } else {
                            gym.equipment.insert(item)
                        }
                    }
                }
            }
        }
        .padding(.top, BFSpacing.lg)
    }

    // MARK: - Actions

    private var footer: some View {
        VStack(spacing: BFSpacing.sm) {
            Button(primaryTitle) {
                switch step {
                case .welcome: step = .training
                case .training: step = .gym
                case .gym: onFinish(setup, unit, gym)
                }
            }
            .buttonStyle(.bfPrimary)

            if step == .gym {
                Button("Skip gym setup") { onFinish(setup, unit, nil) }
                    .buttonStyle(.bfGhost)
            } else if step == .welcome, let onSignIn {
                Button("Sign in", action: onSignIn)
                    .buttonStyle(.bfGhost)
            }
        }
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get started"
        case .training: "Set up my gym"
        case .gym: "View my plan"
        }
    }
}
