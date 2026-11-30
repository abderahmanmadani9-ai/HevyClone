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
        case .weightReps: return String(localized: "Weight & reps")
        case .repsOnly: return String(localized: "Reps only")
        case .bodyweightReps: return String(localized: "Bodyweight reps")
        case .bodyweightAssistedReps: return String(localized: "Assisted bodyweight")
        case .duration: return String(localized: "Duration")
        case .weightDuration: return String(localized: "Weight & duration")
        case .distanceDuration: return String(localized: "Distance & duration")
        case .shortDistanceWeight: return String(localized: "Weight & distance")
        }
    }
}

enum SetField: Hashable { case weight, reps, distance, duration }

enum SetType: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case normal, warmup, dropset, failure

    var menuTitle: String {
        switch self {
        case .normal: return String(localized: "Normal set")
        case .warmup: return String(localized: "Warm-up set")
        case .dropset: return String(localized: "Drop set")
        case .failure: return String(localized: "Failure set")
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
        case .abdominals: return String(localized: "Abdominals")
        case .shoulders: return String(localized: "Shoulders")
        case .biceps: return String(localized: "Biceps")
        case .triceps: return String(localized: "Triceps")
        case .forearms: return String(localized: "Forearms")
        case .quadriceps: return String(localized: "Quadriceps")
        case .hamstrings: return String(localized: "Hamstrings")
        case .calves: return String(localized: "Calves")
        case .glutes: return String(localized: "Glutes")
        case .abductors: return String(localized: "Abductors")
        case .adductors: return String(localized: "Adductors")
        case .lats: return String(localized: "Lats")
        case .traps: return String(localized: "Traps")
        case .chest: return String(localized: "Chest")
        case .cardio: return String(localized: "Cardio")
        case .neck: return String(localized: "Neck")
        case .other: return String(localized: "Other")
        case .upperBack: return String(localized: "Upper back")
        case .lowerBack: return String(localized: "Lower back")
        case .fullBody: return String(localized: "Full body")
        }
    }
}

enum Equipment: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case barbell, dumbbell, kettlebell, machine, plate, suspension, other
    case noEquipment = "none"   // not named `none`, which would clash with Optional.none
    case resistanceBand = "resistance_band"

    var displayName: String {
        switch self {
        case .noEquipment: return String(localized: "No equipment")
        case .resistanceBand: return String(localized: "Resistance band")
        case .barbell: return String(localized: "Barbell")
        case .dumbbell: return String(localized: "Dumbbell")
        case .kettlebell: return String(localized: "Kettlebell")
        case .machine: return String(localized: "Machine")
        case .plate: return String(localized: "Plate")
        case .suspension: return String(localized: "Suspension")
        case .other: return String(localized: "Other")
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
