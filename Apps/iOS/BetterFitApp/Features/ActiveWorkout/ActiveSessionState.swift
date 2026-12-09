import Foundation
import Observation

/// Editing state owned by the active workout, so it survives dismissing the drawer.
@Observable
final class ActiveSessionState {
    var exerciseIndex = 0
    var setIndex = 0
    var setOverrides: [UUID: [(load: Double, reps: Int)]] = [:]
    var restDeadline: Date?
}
