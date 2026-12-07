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

    var quickActionButtons: some View {
        HStack(spacing: 12) {
            quickActionButton(icon: "arrow.triangle.2.circlepath", label: "Swap exercise") {
                dismiss(); onReplace()
            }
            quickActionButton(icon: "link", label: "Superset") {
                dismiss(); onSuperset()
            }
            quickActionButton(icon: "trash", label: "Remove exercise") {
                dismiss(); onDelete()
            }
        }
    }

    func quickActionButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(BFColors.surfaceRaised(for: colorScheme))
                        .frame(width: 48, height: 48)
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                }
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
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
