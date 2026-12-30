import BetterFit
import SwiftUI

// MARK: - Welcome, Goal & Routine Steps

extension OnboardingView {

    // MARK: - Welcome

    var welcomeScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.xxl) {
                Image("IconLettermark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: BFSpacing.md) {
                    BFEyebrow(text: "Personal strength coach")
                    Text("Train with direction")
                        .font(BFTypography.largeTitle)
                        .tracking(BFTypography.displayTracking)
                        .foregroundStyle(BFColors.textPrimary(for: scheme))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(
                        "Set your goal, schedule and equipment. "
                            + "BetterFit builds your first session and adapts as you log."
                    )
                    .font(.body)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
                    .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 0) {
                    BFLedgerRow(
                        systemImage: "target",
                        title: "Matched to your goal",
                        meta: "Sets, reps and rest scaled to how you want to train."
                    )
                    BFLedgerRow(
                        systemImage: "clock.fill",
                        title: "Built for your time",
                        meta: "Sessions sized from 30 to 75 minutes with clear volume."
                    )
                    BFLedgerRow(
                        systemImage: "dumbbell.fill",
                        title: "Uses your equipment",
                        meta: "Full gym, home dumbbells or bodyweight only."
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.xxxl)
            .padding(.bottom, BFSpacing.xxl)
        }
        .bfPageBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingFooterDock(
                primaryTitle: "Get started",
                primaryIdentifier: "onboarding-get-started",
                primaryAction: { advance(to: .goal) },
                secondaryTitle: onSignIn == nil ? nil : "Sign in",
                secondaryIdentifier: "onboarding-sign-in",
                secondaryAction: onSignIn
            )
        }
    }

    // MARK: - Step 1: Goal

    var goalStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.xl) {
                OnboardingStepHeader(
                    eyebrow: "Step 1 · Goal",
                    title: "What are you training for?",
                    subtitle: "Your goal sets rep targets, rest periods and how your plan progresses."
                )

                VStack(spacing: BFSpacing.md) {
                    ForEach(TrainingGoal.onboardingGoals, id: \.self) { goal in
                        OnboardingChoiceRow(
                            title: goal.onboardingTitle,
                            detail: goal.onboardingDetail,
                            badge: goal.repRangeSummary,
                            systemImage: icon(for: goal),
                            isSelected: setup.goal == goal,
                            identifier: "onboarding-goal-\(goal.rawValue)"
                        ) {
                            setup.goal = goal
                        }
                    }
                }
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.lg)
            .padding(.bottom, BFSpacing.xxl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingFooterDock(
                primaryTitle: "Continue",
                primaryIdentifier: "onboarding-next-button",
                primaryAction: { advance(to: .routine) }
            )
        }
    }

    // MARK: - Step 2: Experience, Duration & Schedule

    var routineStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.xl) {
                OnboardingStepHeader(
                    eyebrow: "Step 2 · Training plan",
                    title: "Make a training plan",
                    subtitle: "Dial in your experience, session length and weekly split."
                )

                experienceSection
                durationSection
                scheduleSection
                unitSection
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.lg)
            .padding(.bottom, BFSpacing.xxl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingFooterDock(
                primaryTitle: "Set up my gym",
                primaryIdentifier: "onboarding-next-button",
                primaryAction: { advance(to: .gym) }
            )
        }
    }

    private var experienceSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.md) {
            BFSectionHeader(title: "Experience level")
            ForEach(TrainingExperience.allCases) { level in
                OnboardingChoiceRow(
                    title: level.title,
                    detail: level.detail,
                    badge: level.volumeSummary,
                    isSelected: setup.experience == level,
                    identifier: "onboarding-experience-\(level.rawValue)"
                ) {
                    setup.experience = level
                }
            }
        }
    }

    private var durationSection: some View {
        let columns = [GridItem(.adaptive(minimum: 140), spacing: BFSpacing.sm)]
        return VStack(alignment: .leading, spacing: BFSpacing.md) {
            BFSectionHeader(title: "Workout duration") {
                Text(setup.durationOption.detail)
                    .font(.caption)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
            LazyVGrid(columns: columns, spacing: BFSpacing.sm) {
                ForEach(WorkoutDurationOption.allCases) { option in
                    OnboardingDurationTile(
                        option: option,
                        exerciseCount: option.exerciseCount(for: setup.experience),
                        isSelected: setup.durationOption == option
                    ) {
                        setup.durationOption = option
                    }
                }
            }
        }
    }

    private var scheduleSection: some View {
        let recommendedSplit = TrainingSplit.recommended(forDaysPerWeek: setup.daysPerWeek)
        return VStack(alignment: .leading, spacing: BFSpacing.md) {
            BFSectionHeader(title: "Weekly schedule")

            BFDSCard {
                HStack(spacing: BFSpacing.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(setup.daysPerWeek) \(setup.daysPerWeek == 1 ? "day" : "days") per week")
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(BFColors.textPrimary(for: scheme))
                            .accessibilityIdentifier("onboarding-days-value")
                        Text("Recommended split: \(recommendedSplit.rawValue)")
                            .font(.caption)
                            .foregroundStyle(BFColors.textSecondary(for: scheme))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: BFSpacing.sm) {
                        BFIconButton(
                            systemImage: "minus",
                            accessibilityLabel: "Decrease days per week",
                            size: BFControlSize.minTapTarget
                        ) {
                            updateDaysPerWeek(setup.daysPerWeek - 1)
                        }
                        .disabled(setup.daysPerWeek <= 1)
                        .opacity(setup.daysPerWeek <= 1 ? 0.4 : 1)
                        .accessibilityIdentifier("onboarding-days-decrement")

                        BFIconButton(
                            systemImage: "plus",
                            accessibilityLabel: "Increase days per week",
                            size: BFControlSize.minTapTarget
                        ) {
                            updateDaysPerWeek(setup.daysPerWeek + 1)
                        }
                        .disabled(setup.daysPerWeek >= 7)
                        .opacity(setup.daysPerWeek >= 7 ? 0.4 : 1)
                        .accessibilityIdentifier("onboarding-days-increment")
                    }
                }
            }

            ForEach(TrainingSplit.allCases) { split in
                OnboardingChoiceRow(
                    title: split.rawValue,
                    detail: split.detail,
                    badge: split == recommendedSplit ? "Recommended for \(setup.daysPerWeek) days" : nil,
                    isSelected: setup.split == split,
                    identifier: "onboarding-split-\(split.rawValue)"
                ) {
                    selectSplit(split)
                }
            }
        }
    }

    private var unitSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.md) {
            BFSectionHeader(title: "Weight unit")
            HStack(spacing: BFSpacing.sm) {
                ForEach(WeightUnitSetting.allCases) { option in
                    OnboardingPillButton(
                        title: option == .lbs ? "Pounds (lbs)" : "Kilograms (kg)",
                        isSelected: unit == option,
                        identifier: "onboarding-unit-\(option.rawValue)"
                    ) {
                        unit = option
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func icon(for goal: TrainingGoal) -> String {
        switch goal {
        case .strength, .powerlifting: return "bolt.fill"
        case .hypertrophy: return "figure.strengthtraining.traditional"
        case .generalFitness: return "figure.mixed.cardio"
        case .endurance, .weightLoss: return "flame.fill"
        }
    }
}
