import Foundation
import GRDB

// Record types for routines and personal records, mirroring replica/schema.sql.

struct RoutineFolder: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "routine_folder"
    var id: String
    var title: String
    var position: Int
    var createdAt: Date
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title, position
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct Routine: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "routine"
    var id: String
    var folderId: String?
    var title: String
    var notes: String?
    var position: Int
    var createdAt: Date
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title, notes, position
        case folderId = "folder_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct RoutineExercise: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "routine_exercise"
    var id: String
    var routineId: String
    var exerciseTemplateId: String
    var position: Int
    var supersetGroup: Int?
    var restSeconds: Int?
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case id, position, notes
        case routineId = "routine_id"
        case exerciseTemplateId = "exercise_template_id"
        case supersetGroup = "superset_group"
        case restSeconds = "rest_seconds"
    }
}

struct RoutineSet: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "routine_set"
    var id: String
    var routineExerciseId: String
    var position: Int
    var type: SetType
    var weightKg: Double?
    var reps: Int?
    var repRangeLow: Int?
    var repRangeHigh: Int?
    var distanceM: Double?
    var durationS: Int?

    enum CodingKeys: String, CodingKey {
        case id, position, type, reps
        case routineExerciseId = "routine_exercise_id"
        case weightKg = "weight_kg"
        case repRangeLow = "rep_range_low"
        case repRangeHigh = "rep_range_high"
        case distanceM = "distance_m"
        case durationS = "duration_s"
    }
}

enum RecordKind: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case best1RM = "best_1rm"
    case heaviestWeight = "heaviest_weight"
    case bestSetVolume = "best_set_volume"
    case bestSessionVolume = "best_session_volume"
    case mostReps = "most_reps"
    case mostSessionReps = "most_session_reps"
    case longestDuration = "longest_duration"
    case longestDistance = "longest_distance"
    case repMax = "rep_max"

    var title: String {
        switch self {
        case .best1RM: return String(localized: "Estimated 1RM")
        case .heaviestWeight: return String(localized: "Heaviest weight")
        case .bestSetVolume: return String(localized: "Best set volume")
        case .bestSessionVolume: return String(localized: "Best session volume")
        case .mostReps: return String(localized: "Most reps in a set")
        case .mostSessionReps: return String(localized: "Most reps in a session")
        case .longestDuration: return String(localized: "Longest time")
        case .longestDistance: return String(localized: "Longest distance")
        case .repMax: return String(localized: "Rep max")
        }
    }

    var badge: String {
        switch self {
        case .best1RM: return String(localized: "1RM")
        case .heaviestWeight: return String(localized: "Heaviest")
        case .bestSetVolume: return String(localized: "Set volume")
        case .bestSessionVolume: return String(localized: "Volume")
        case .mostReps, .mostSessionReps: return String(localized: "Reps")
        case .longestDuration: return String(localized: "Time")
        case .longestDistance: return String(localized: "Distance")
        case .repMax: return String(localized: "Rep max")
        }
    }
}

struct PersonalRecord: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "personal_record"
    var id: String
    var exerciseTemplateId: String
    var kind: RecordKind
    var reps: Int
    var value: Double
    var workoutId: String
    var workoutSetId: String?
    var achievedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, kind, reps, value
        case exerciseTemplateId = "exercise_template_id"
        case workoutId = "workout_id"
        case workoutSetId = "workout_set_id"
        case achievedAt = "achieved_at"
    }
}
