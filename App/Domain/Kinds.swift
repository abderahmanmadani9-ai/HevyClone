import Foundation
import GRDB

/// How an exercise is tracked. Raw values match the `exercise_template.type` check constraint.
enum ExerciseType: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case weightReps = "weight_reps"
    case repsOnly = "reps_only"
    case bodyweightReps = "bodyweight_reps"
    case bodyweightAssistedReps = "bodyweight_assisted_reps"
    case duration = "duration"
    case weightDuration = "weight_duration"
    case distanceDuration = "distance_duration"
    case shortDistanceWeight = "short_distance_weight"

    /// The input columns a set row shows, in order.
    var fields: [SetField] {
        switch self {
        case .weightReps, .bodyweightAssistedReps: return [.weight, .reps]
        case .repsOnly, .bodyweightReps: return [.reps]
        case .duration: return [.duration]
        case .weightDuration: return [.weight, .duration]
        case .distanceDuration: return [.distance, .duration]
        case .shortDistanceWeight: return [.weight, .distance]
        }
    }

    var isAssisted: Bool { self == .bodyweightAssistedReps }

    /// Long distances (km / mi) vs short ones (metres).
    var usesLongDistance: Bool { self == .distanceDuration }

    var displayName: String {
        switch self {
        case .weightReps: return "Weight & reps"
        case .repsOnly: return "Reps only"
        case .bodyweightReps: return "Bodyweight reps"
        case .bodyweightAssistedReps: return "Assisted bodyweight"
        case .duration: return "Duration"
        case .weightDuration: return "Weight & duration"
        case .distanceDuration: return "Distance & duration"
        case .shortDistanceWeight: return "Weight & distance"
        }
    }
}

enum SetField: Hashable { case weight, reps, distance, duration }

enum SetType: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case normal, warmup, dropset, failure

    var menuTitle: String {
        switch self {
        case .normal: return "Normal set"
        case .warmup: return "Warm-up set"
        case .dropset: return "Drop set"
        case .failure: return "Failure set"
        }
    }
}

enum Muscle: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case abdominals, shoulders, biceps, triceps, forearms, quadriceps, hamstrings, calves, glutes,
         abductors, adductors, lats, traps, chest, cardio, neck, other
    case upperBack = "upper_back"
    case lowerBack = "lower_back"
    case fullBody = "full_body"

    var displayName: String {
        switch self {
        case .upperBack: return "Upper back"
        case .lowerBack: return "Lower back"
        case .fullBody: return "Full body"
        default: return rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }
}

enum Equipment: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case barbell, dumbbell, kettlebell, machine, plate, suspension, other
    case noEquipment = "none"   // not named `none`, which would clash with Optional.none
    case resistanceBand = "resistance_band"

    var displayName: String {
        switch self {
        case .noEquipment: return "No equipment"
        case .resistanceBand: return "Resistance band"
        default: return rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }

    var symbol: String {
        switch self {
        case .barbell, .dumbbell, .plate: return "dumbbell.fill"
        case .kettlebell: return "scalemass.fill"
        case .machine: return "gearshape.fill"
        case .resistanceBand, .suspension: return "link"
        case .noEquipment: return "figure.strengthtraining.functional"
        case .other: return "circle.grid.cross.fill"
        }
    }
}
