import BetterFit
import SwiftUI

// MARK: - Exercise Detail Sheet — header, quick actions & style

extension ExerciseDetailSheet {

    // MARK: - Header

    var exerciseHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(exercise.displayName)
                .bfHeading(theme: theme, size: 28, relativeTo: .title)

            HStack(spacing: 12) {
                Label(exercise.displayCategory.rawValue, systemImage: categoryIcon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))

                if !exercise.muscleGroups.isEmpty {
                    Text("•").foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    Text(exercise.muscleGroups.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                }
            }
        }
    }

    // MARK: - Quick actions

    var exerciseActions: some View {
        HStack(spacing: BFSpacing.sm) {
            BFDockButton(
                systemImage: "arrow.triangle.2.circlepath", label: "Swap exercise", size: BFControlSize.minTapTarget
            ) {
                dismiss(); onReplace()
            }
            BFDockButton(systemImage: "link", label: "Superset", size: BFControlSize.minTapTarget) {
                dismiss(); onSuperset()
            }
            BFDockButton(systemImage: "trash", label: "Remove exercise", size: BFControlSize.minTapTarget) {
                dismiss(); onDelete()
            }
        }
    }

    // MARK: - Style

    var categoryIcon: String {
        switch exercise.displayCategory {
        case .push: return "arrow.up.circle"
        case .pull: return "arrow.down.circle"
        case .legs: return "figure.walk"
        case .core: return "circle.hexagongrid"
        case .cardio: return "heart"
        case .compound: return "dumbbell"
        case .all: return "figure.mixed.cardio"
        }
    }
}
