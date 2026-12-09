import BetterFit
import SwiftUI

// MARK: - Equipment presentation

extension Equipment {
    /// Sentence-case label for lists and pickers.
    var label: String {
        switch self {
        case .barbell: return "Barbell"
        case .dumbbell: return "Dumbbell"
        case .kettlebell: return "Kettlebell"
        case .machine: return "Machine"
        case .cable: return "Cable"
        case .bodyweight: return "Bodyweight"
        case .bands: return "Bands"
        case .other: return "Other"
        }
    }

    /// SF Symbol for the row tile. Kept semibold and visually consistent
    /// with the rest of the interface.
    var systemImage: String {
        switch self {
        case .barbell: return "figure.strengthtraining.traditional"
        case .dumbbell: return "dumbbell.fill"
        case .kettlebell: return "figure.strengthtraining.functional"
        case .machine: return "gearshape.fill"
        case .cable: return "cable.connector"
        case .bodyweight: return "figure.stand"
        case .bands: return "circle.dashed"
        case .other: return "ellipsis.circle"
        }
    }

    /// Short line explaining what the equipment covers, shown as row meta.
    var detail: String {
        switch self {
        case .barbell: return "Plates, bar and a rack"
        case .dumbbell: return "Free weights"
        case .kettlebell: return "Swing and carry work"
        case .machine: return "Fixed-path stations"
        case .cable: return "Cable stack and attachments"
        case .bodyweight: return "No equipment needed"
        case .bands: return "Loops and handles"
        case .other: return "Anything not listed"
        }
    }
}
