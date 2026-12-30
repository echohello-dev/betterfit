import BetterFit
import SwiftUI

// MARK: - Gym & Plan Review Steps

extension OnboardingView {

    // MARK: - Step 3: Gym & Equipment

    var gymStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.lg) {
                OnboardingStepHeader(
                    eyebrow: "Step 3 · Equipment",
                    title: "Set up your gym",
                    subtitle: "Select what you have available. You can change this on Plan anytime."
                )

                locationNameField
                equipmentPresetsSection

                VStack(spacing: 0) {
                    BFSectionRule(
                        label: "Equipment",
                        trailing: "\(gym.equipment.count) of \(Equipment.allCases.count) selected"
                    )
                    ForEach(Equipment.allCases, id: \.self) { item in
                        GymEquipmentRow(
                            equipment: item,
                            isAvailable: gym.equipment.contains(item)
                        ) {
                            toggleEquipment(item)
                        }
                    }
                }
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.lg)
            .padding(.bottom, BFSpacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if showEquipmentGuardNotice {
                    equipmentGuardBanner
                        .padding(.horizontal, BFSpacing.pageHorizontal)
                        .padding(.top, BFSpacing.md)
                        .padding(.bottom, BFSpacing.xs)
                        .background(BFColors.background(for: scheme))
                        .overlay(alignment: .top) {
                            BFDivider()
                        }
                }
                OnboardingFooterDock(
                    primaryTitle: "Preview my plan",
                    primaryIdentifier: "onboarding-next-button",
                    primaryAction: { reviewPlan(skippingGym: false) },
                    secondaryTitle: "Skip gym setup",
                    secondaryIdentifier: "onboarding-skip-gym",
                    secondaryAction: { reviewPlan(skippingGym: true) }
                )
            }
        }
    }

    private var locationNameField: some View {
        VStack(alignment: .leading, spacing: BFSpacing.xs) {
            Text("Location name")
                .font(.caption.weight(.semibold))
                .foregroundStyle(BFColors.textSecondary(for: scheme))
            TextField("My gym", text: $gym.name)
                .font(.body)
                .padding(.horizontal, BFSpacing.md)
                .frame(minHeight: BFControlSize.minTapTarget)
                .background(
                    RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                        .fill(BFColors.surface(for: scheme))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                        .stroke(BFColors.border(for: scheme), lineWidth: 1)
                }
                .accessibilityLabel("Location name")
                .accessibilityIdentifier("onboarding-gym-name")
        }
    }

    private var equipmentPresetsSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFSectionHeader(title: "Quick presets")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BFSpacing.sm) {
                    ForEach(OnboardingEquipmentPreset.allCases) { preset in
                        OnboardingPillButton(
                            title: preset.title,
                            isSelected: gym.equipment == preset.equipment,
                            identifier: "onboarding-preset-\(preset.rawValue)"
                        ) {
                            applyPreset(preset)
                        }
                    }
                }
            }
        }
    }

    private var equipmentGuardBanner: some View {
        HStack(alignment: .top, spacing: BFSpacing.sm) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(BFColors.accentText(for: scheme))
                .accessibilityHidden(true)
            Text("Keep at least one equipment option selected so BetterFit can build your first workout.")
                .font(.footnote)
                .foregroundStyle(BFColors.textPrimary(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(BFSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .fill(BFColors.surfaceRaised(for: scheme))
        )
        .overlay {
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .stroke(BFColors.accentText(for: scheme), lineWidth: 1)
        }
        .accessibilityIdentifier("onboarding-equipment-guard-note")
    }

    // MARK: - Step 4: Plan Review

    var reviewStep: some View {
        let exercises = firstWorkoutExercises
        let trimmedGym = previewGym.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let gymLabel = trimmedGym.isEmpty ? GymProfileSet.defaultProfileName : trimmedGym
        let equipmentLabel = TrainingSetupPreferences.equipmentSummary(previewEquipment)
        let sessionTitle = "\(setup.firstWorkoutType.rawValue) Day"

        return ScrollView {
            VStack(alignment: .leading, spacing: BFSpacing.xl) {
                OnboardingStepHeader(
                    eyebrow: "Step 4 · Ready",
                    title: "Your plan is ready",
                    subtitle: "Review your setup and first workout. Go back anytime to adjust."
                )

                BFDSCard {
                    VStack(alignment: .leading, spacing: BFSpacing.md) {
                        reviewSpecRow(label: "Goal", value: setup.goal.onboardingTitle)
                        BFDivider()
                        reviewSpecRow(label: "Experience", value: setup.experience.title)
                        BFDivider()
                        reviewSpecRow(
                            label: "Schedule",
                            value: "\(setup.daysPerWeek) days/wk · \(setup.split.rawValue)"
                        )
                        BFDivider()
                        reviewSpecRow(
                            label: "Session",
                            value: "\(setup.workoutDurationMinutes) min · \(unit.rawValue)"
                        )
                        BFDivider()
                        reviewSpecRow(
                            label: "Gym",
                            value: "\(gymLabel) · \(equipmentLabel)"
                        )
                    }
                }
                .accessibilityIdentifier("onboarding-review-summary")

                VStack(alignment: .leading, spacing: 0) {
                    BFSectionRule(
                        label: "First workout · \(sessionTitle)",
                        trailing: "\(exercises.count) exercises · \(setup.workoutDurationMinutes) min"
                    )

                    ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                        BFLedgerRow(
                            gutter: String(format: "%02d", index + 1),
                            gutterAccent: index == 0,
                            thumbnail: ExerciseDemoThumbnail.image(
                                for: exercise.name,
                                style: exerciseDemoStyle,
                                colorScheme: scheme
                            ),
                            title: exercise.name,
                            meta: "\(exercise.displaySetsInfo) · \(exercise.muscleGroups.joined(separator: ", "))",
                            accentEdge: index == 0
                        )
                        .accessibilityIdentifier("onboarding-preview-exercise-\(index)")
                    }
                }
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.lg)
            .padding(.bottom, BFSpacing.xxl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OnboardingFooterDock(
                primaryTitle: "View my plan",
                primaryIdentifier: "onboarding-finish-button",
                primaryAction: finishReview
            )
        }
    }

    private func reviewSpecRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: BFSpacing.md) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
            Spacer(minLength: BFSpacing.sm)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BFColors.textPrimary(for: scheme))
                .multilineTextAlignment(.trailing)
        }
    }
}
