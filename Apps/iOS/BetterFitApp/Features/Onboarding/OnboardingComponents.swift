import BetterFit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - Step Progress Indicator

struct OnboardingProgressPill: View {
    let currentStep: Int
    let totalSteps: Int

    @Environment(\.colorScheme) private var scheme

    private var progress: Double {
        guard totalSteps > 0 else { return 0 }
        return Double(currentStep) / Double(totalSteps)
    }

    var body: some View {
        HStack(spacing: BFSpacing.sm) {
            BFBar(progress: progress, color: BFColors.accentText(for: scheme))
                .frame(width: 84)
            Text("\(currentStep)/\(totalSteps)")
                .font(BFTypography.captionEmphasis)
                .monospacedDigit()
                .foregroundStyle(BFColors.textSecondary(for: scheme))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("Step \(currentStep) of \(totalSteps)")
        .accessibilityIdentifier("onboarding-progress")
    }
}

// MARK: - Step Header

struct OnboardingStepHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFEyebrow(text: eyebrow)
            Text(title)
                .font(BFTypography.largeTitle)
                .tracking(BFTypography.displayTracking)
                .foregroundStyle(BFColors.textPrimary(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Selectable Choice Row

struct OnboardingChoiceRow: View {
    let title: String
    let detail: String
    var badge: String?
    var systemImage: String?
    let isSelected: Bool
    let identifier: String
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            triggerSelectionHaptic()
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                action()
            }
        } label: {
            HStack(alignment: .top, spacing: BFSpacing.md) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(
                            isSelected
                                ? BFColors.accentText(for: scheme)
                                : BFColors.textSecondary(for: scheme)
                        )
                        .frame(width: 34, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(
                                    isSelected
                                        ? BFColors.accentSurface
                                        : BFColors.surfaceRaised(for: scheme)
                                )
                        )
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: BFSpacing.xs) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(BFColors.textPrimary(for: scheme))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(BFColors.textSecondary(for: scheme))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    if let badge {
                        Text(badge)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(
                                isSelected
                                    ? BFColors.accentText(for: scheme)
                                    : BFColors.textTertiary(for: scheme)
                            )
                            .padding(.top, 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(
                        isSelected
                            ? BFColors.accentText(for: scheme)
                            : BFColors.textTertiary(for: scheme)
                    )
                    .padding(.top, 2)
                    .accessibilityHidden(true)
            }
            .padding(BFSpacing.lg)
            .frame(minHeight: BFControlSize.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                    .fill(BFColors.surface(for: scheme))
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    UnevenRoundedRectangle(
                        topLeadingRadius: BFRadius.card,
                        bottomLeadingRadius: BFRadius.card,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(BFColors.accent)
                    .frame(width: 4)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                    .stroke(
                        isSelected ? BFColors.accentText(for: scheme) : BFColors.border(for: scheme),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Duration Option Tile

struct OnboardingDurationTile: View {
    let option: WorkoutDurationOption
    let exerciseCount: Int
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            triggerSelectionHaptic()
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                action()
            }
        } label: {
            VStack(alignment: .leading, spacing: BFSpacing.xs) {
                HStack(alignment: .center) {
                    Text(option.title)
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(BFColors.textPrimary(for: scheme))
                    Spacer(minLength: 4)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(
                            isSelected
                                ? BFColors.accentText(for: scheme)
                                : BFColors.textTertiary(for: scheme)
                        )
                        .accessibilityHidden(true)
                }

                Text("\(exerciseCount) exercises")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        isSelected
                            ? BFColors.accentText(for: scheme)
                            : BFColors.textSecondary(for: scheme)
                    )
            }
            .padding(BFSpacing.md)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .fill(BFColors.surface(for: scheme))
            )
            .overlay {
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .stroke(
                        isSelected ? BFColors.accentText(for: scheme) : BFColors.border(for: scheme),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding-duration-\(option.minutes)")
        .accessibilityLabel(option.title)
        .accessibilityValue(isSelected ? "Selected, \(exerciseCount) exercises" : "\(exerciseCount) exercises")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Option Pill Button (Unit / Presets)

struct OnboardingPillButton: View {
    let title: String
    var systemImage: String?
    let isSelected: Bool
    let identifier: String
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button {
            triggerSelectionHaptic()
            action()
        } label: {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(
                isSelected
                    ? BFColors.accentText(for: scheme)
                    : BFColors.textPrimary(for: scheme)
            )
            .padding(.horizontal, BFSpacing.md)
            .padding(.vertical, 10)
            .frame(minHeight: BFControlSize.minTapTarget)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? BFColors.accentSurface : BFColors.surfaceRaised(for: scheme))
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(
                        isSelected ? BFColors.accentText(for: scheme) : BFColors.border(for: scheme),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Footer Action Dock

struct OnboardingFooterDock: View {
    let primaryTitle: String
    let primaryIdentifier: String
    let primaryAction: () -> Void
    var secondaryTitle: String?
    var secondaryIdentifier: String?
    var secondaryAction: (() -> Void)?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: BFSpacing.sm) {
            Button(primaryTitle, action: primaryAction)
                .buttonStyle(OnboardingPrimaryButtonStyle())
                .accessibilityIdentifier(primaryIdentifier)

            if let secondaryTitle, let secondaryAction {
                Button(secondaryTitle, action: secondaryAction)
                    .buttonStyle(.bfGhost)
                    .frame(minHeight: BFControlSize.minTapTarget)
                    .accessibilityIdentifier(secondaryIdentifier ?? secondaryTitle)
            }
        }
        .padding(.horizontal, BFSpacing.pageHorizontal)
        .padding(.top, BFSpacing.md)
        .padding(.bottom, BFSpacing.lg)
        .background(BFColors.background(for: scheme))
        .overlay(alignment: .top) {
            BFDivider()
        }
    }
}

/// Primary yellow CTA that scales cleanly for Dynamic Type without vertical clipping.
private struct OnboardingPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(BFColors.accentInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, BFSpacing.lg)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: BFControlSize.buttonLarge)
            .background(
                Capsule(style: .continuous)
                    .fill(BFColors.accent)
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Haptic Helper

private func triggerSelectionHaptic() {
    #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
    #endif
}
