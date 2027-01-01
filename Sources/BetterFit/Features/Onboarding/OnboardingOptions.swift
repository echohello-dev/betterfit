import Foundation

// MARK: - Training Experience

/// Lifter experience level collected during onboarding.
public enum TrainingExperience: String, Codable, CaseIterable, Identifiable, Sendable {
    case beginner
    case intermediate
    case advanced

    public var id: String { rawValue }

    public init(isNewToTraining: Bool) {
        self = isNewToTraining ? .beginner : .intermediate
    }

    public var isNewToTraining: Bool {
        self == .beginner
    }

    public var title: String {
        switch self {
        case .beginner: return "Beginner"
        case .intermediate: return "Intermediate"
        case .advanced: return "Advanced"
        }
    }

    public var detail: String {
        switch self {
        case .beginner:
            return "New to strength training or returning after a break. Manageable volume and core lifts."
        case .intermediate:
            return "Training consistently for 6+ months. Balanced sets across primary and accessory lifts."
        case .advanced:
            return "Experienced lifter ready for higher working volume and heavier progression."
        }
    }

    public var volumeSummary: String {
        switch self {
        case .beginner: return "2–3 sets per exercise"
        case .intermediate: return "3–4 sets per exercise"
        case .advanced: return "4–5 sets per exercise"
        }
    }

    /// Default working sets for an exercise given the chosen session duration.
    public func setsPerExercise(forDurationMinutes minutes: Int, isPrimary: Bool) -> Int {
        switch self {
        case .beginner:
            return (minutes >= 60 && isPrimary) ? 3 : 2
        case .intermediate:
            return (minutes >= 60 && isPrimary) ? 4 : 3
        case .advanced:
            return (minutes >= 60 && isPrimary) ? 5 : 4
        }
    }
}

// MARK: - Workout Duration Option

/// Supported session duration presets for onboarding and plan generation.
public enum WorkoutDurationOption: Int, Codable, CaseIterable, Identifiable, Sendable {
    case short = 30
    case standard = 45
    case extended = 60
    case long = 75

    public var id: Int { rawValue }
    public var minutes: Int { rawValue }

    public var title: String {
        "\(rawValue) min"
    }

    public var detail: String {
        switch self {
        case .short: return "Focused essentials for tight schedules"
        case .standard: return "Balanced strength session"
        case .extended: return "Full primary and accessory work"
        case .long: return "High-volume training session"
        }
    }

    /// Target number of exercises for a session of this length and experience level.
    public func exerciseCount(for experience: TrainingExperience) -> Int {
        switch self {
        case .short:
            return experience == .beginner ? 3 : 4
        case .standard:
            return experience == .beginner ? 4 : 5
        case .extended:
            return experience == .beginner ? 5 : 6
        case .long:
            return experience == .beginner ? 6 : 7
        }
    }

    public static func nearest(to minutes: Int) -> WorkoutDurationOption {
        allCases.min { abs($0.rawValue - minutes) < abs($1.rawValue - minutes) } ?? .standard
    }
}

// MARK: - Training Split

/// Weekly workout split pattern.
public enum TrainingSplit: String, Codable, CaseIterable, Identifiable, Sendable {
    case fullBody = "Full body"
    case upperLower = "Upper / lower"
    case pushPullLegs = "Push / pull / legs"

    public var id: String { rawValue }

    public var detail: String {
        switch self {
        case .fullBody:
            return "Train legs, push and pull each session. Ideal for 1–3 days per week."
        case .upperLower:
            return "Alternate upper and lower body days. Great fit for 4 days per week."
        case .pushPullLegs:
            return "Focus each session on push, pull or legs. Best for 5–6 days per week."
        }
    }

    public var sessionKinds: [PlannedSessionKind] {
        switch self {
        case .fullBody: return [.fullBody]
        case .upperLower: return [.upper, .lower]
        case .pushPullLegs: return [.push, .pull, .legs]
        }
    }

    public static func recommended(forDaysPerWeek days: Int) -> TrainingSplit {
        switch days {
        case ...3: return .fullBody
        case 4: return .upperLower
        default: return .pushPullLegs
        }
    }
}

// MARK: - Planned Session Kind & Movement Group

/// Platform-neutral training session focus derived from `TrainingSplit`.
public enum PlannedSessionKind: String, Codable, CaseIterable, Sendable {
    case push = "Push"
    case pull = "Pull"
    case legs = "Legs"
    case upper = "Upper"
    case lower = "Lower"
    case fullBody = "Full Body"

    public var movementGroups: [OnboardingMovementGroup] {
        switch self {
        case .push: return [.push]
        case .pull: return [.pull]
        case .legs, .lower: return [.legs]
        case .upper: return [.push, .pull]
        case .fullBody: return [.legs, .push, .pull]
        }
    }
}

/// Movement bucket used to assemble balanced starter sessions.
public enum OnboardingMovementGroup: String, Codable, CaseIterable, Sendable {
    case legs
    case push
    case pull
    case core
}

// MARK: - Equipment Presets

/// Quick equipment presets for faster onboarding gym setup.
public enum OnboardingEquipmentPreset: String, CaseIterable, Identifiable, Sendable {
    case fullGym
    case homeDumbbells
    case bodyweightOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fullGym: return "Full gym"
        case .homeDumbbells: return "Home dumbbells"
        case .bodyweightOnly: return "Bodyweight only"
        }
    }

    public var equipment: Set<Equipment> {
        switch self {
        case .fullGym: return Set(Equipment.allCases)
        case .homeDumbbells: return [.dumbbell, .bodyweight, .bands]
        case .bodyweightOnly: return [.bodyweight]
        }
    }
}

// MARK: - Prescribed Exercise

/// Platform-neutral exercise prescription generated from onboarding choices.
public struct OnboardingPrescribedExercise: Equatable, Sendable {
    public let name: String
    public let group: OnboardingMovementGroup
    public let sets: Int
    public let reps: String
    public let muscleGroups: [String]
    public let equipmentRequired: Equipment
    public let restSeconds: Int

    public init(
        name: String,
        group: OnboardingMovementGroup,
        sets: Int,
        reps: String,
        muscleGroups: [String],
        equipmentRequired: Equipment,
        restSeconds: Int
    ) {
        self.name = name
        self.group = group
        self.sets = sets
        self.reps = reps
        self.muscleGroups = muscleGroups
        self.equipmentRequired = equipmentRequired
        self.restSeconds = restSeconds
    }
}

// MARK: - TrainingGoal Onboarding Metadata

extension TrainingGoal {
    /// Core goals offered in first-run onboarding.
    public static let onboardingGoals: [TrainingGoal] = [
        .strength,
        .hypertrophy,
        .generalFitness,
        .endurance
    ]

    public var onboardingTitle: String {
        switch self {
        case .strength: return "Build strength"
        case .hypertrophy: return "Build muscle"
        case .generalFitness: return "General fitness"
        case .endurance: return "Improve endurance"
        case .powerlifting: return "Powerlifting"
        case .weightLoss: return "Lean conditioning"
        }
    }

    public var onboardingDetail: String {
        switch self {
        case .strength:
            return "Heavier compound lifts with lower reps (3–5) and longer rest."
        case .hypertrophy:
            return "Moderate rep ranges (8–12) focused on muscle growth and volume."
        case .generalFitness:
            return "Well-rounded strength, movement quality and steady conditioning."
        case .endurance:
            return "Higher rep sets (15–20) with shorter rest to build stamina."
        case .powerlifting:
            return "Peak force on squat, bench and deadlift with heavy sets."
        case .weightLoss:
            return "Higher-tempo strength circuits with brief rest periods."
        }
    }

    public var repRangeSummary: String {
        "\(repRange.lowerBound)–\(repRange.upperBound) reps · \(Int(restTime))s rest"
    }
}
