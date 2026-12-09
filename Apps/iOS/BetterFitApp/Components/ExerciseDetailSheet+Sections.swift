import BetterFit
import SwiftUI

// MARK: - Exercise Detail Sheet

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

    // MARK: - Exercise actions

    @ViewBuilder
    var exerciseActions: some View {
        Button("Swap exercise", systemImage: "arrow.triangle.2.circlepath") {
            dismiss()
            onReplace()
        }
        Button("Superset", systemImage: "link") {
            dismiss()
            onSuperset()
        }
        Button("Remove exercise", systemImage: "trash", role: .destructive) {
            dismiss()
            onDelete()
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
