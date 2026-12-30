import Foundation

/// Confirmed progress for an unfinished workout, separate from completed history.
public struct WorkoutDraft: Codable, Equatable {
    public var workout: Workout
    public var exerciseIndex: Int
    public var setIndex: Int
    public var restDeadline: Date?

    public init(workout: Workout, exerciseIndex: Int = 0, setIndex: Int = 0, restDeadline: Date? = nil) {
        self.workout = workout
        self.exerciseIndex = exerciseIndex
        self.setIndex = setIndex
        self.restDeadline = restDeadline
    }
}
