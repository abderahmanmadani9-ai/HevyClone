import Foundation
import GRDB

// Record types mirror replica/schema.sql. CodingKeys spell the snake_case column names out,
// so nothing depends on automatic key conversion. Columns a type leaves out keep their SQL default.

struct AppSettings: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "settings"

    var id: Int = 1
    var weightUnit: WeightUnit
    var distanceUnit: DistanceUnit
    var defaultRestSeconds: Int?
    var includeWarmupsInStats: Bool
    var keepAwake: Bool
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case weightUnit = "weight_unit"
        case distanceUnit = "distance_unit"
        case defaultRestSeconds = "default_rest_seconds"
        case includeWarmupsInStats = "include_warmups_in_stats"
        case keepAwake = "keep_awake"
        case updatedAt = "updated_at"
    }
}

struct ExerciseTemplate: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "exercise_template"

    var id: String
    var title: String
    var type: ExerciseType
    var primaryMuscle: Muscle
    var equipment: Equipment
    var isCustom: Bool
    var instructions: String?
    var pinnedNote: String?
    var restSeconds: Int?
    var archivedAt: Date?
    var searchKey: String
    var createdAt: Date
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title, type, equipment, instructions
        case primaryMuscle = "primary_muscle"
        case isCustom = "is_custom"
        case pinnedNote = "pinned_note"
        case restSeconds = "rest_seconds"
        case archivedAt = "archived_at"
        case searchKey = "search_key"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    static func searchKey(for title: String) -> String {
        title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}

struct ExerciseSecondaryMuscle: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "exercise_secondary_muscle"
    var exerciseTemplateId: String
    var muscle: Muscle

    enum CodingKeys: String, CodingKey {
        case exerciseTemplateId = "exercise_template_id"
        case muscle
    }
}

struct Workout: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "workout"

    var id: String
    var routineId: String?
    var title: String
    var notes: String?
    var startTime: Date
    var endTime: Date?
    var isInProgress: Bool
    var pausedSeconds: Int
    var restEndsAt: Date?
    var restExerciseId: String?
    var createdAt: Date
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title
        case routineId = "routine_id"
        case notes = "description"
        case startTime = "start_time"
        case endTime = "end_time"
        case isInProgress = "is_in_progress"
        case pausedSeconds = "paused_seconds"
        case restEndsAt = "rest_ends_at"
        case restExerciseId = "rest_exercise_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    /// Length in seconds: end (or now) minus start, minus paused time.
    func elapsedSeconds(now: Date = Date()) -> Int {
        let end = endTime ?? now
        return max(0, Int(end.timeIntervalSince(startTime)) - pausedSeconds)
    }
}

struct WorkoutExercise: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "workout_exercise"

    var id: String
    var workoutId: String
    var exerciseTemplateId: String
    var position: Int
    var supersetGroup: Int?
    var restSeconds: Int?
    var notes: String?

    enum CodingKeys: String, CodingKey {
        case id, position, notes
        case workoutId = "workout_id"
        case exerciseTemplateId = "exercise_template_id"
        case supersetGroup = "superset_group"
        case restSeconds = "rest_seconds"
    }
}

struct WorkoutSet: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "workout_set"

    var id: String
    var workoutExerciseId: String
    var position: Int
    var type: SetType = .normal
    var weightKg: Double?
    var reps: Int?
    var distanceM: Double?
    var durationS: Int?
    var rpe: Double?
    var completed: Bool = false
    var completedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, position, type, reps, rpe, completed
        case workoutExerciseId = "workout_exercise_id"
        case weightKg = "weight_kg"
        case distanceM = "distance_m"
        case durationS = "duration_s"
        case completedAt = "completed_at"
    }

    /// True when every field this exercise type needs has a value.
    func isComplete(for type: ExerciseType) -> Bool {
        type.fields.allSatisfy { field in
            switch field {
            case .weight: return weightKg != nil
            case .reps: return reps != nil
            case .distance: return distanceM != nil
            case .duration: return durationS != nil
            }
        }
    }

    /// Copies the measured values (not identity, type or completion) from another set.
    mutating func copyValues(from other: WorkoutSet) {
        weightKg = other.weightKg
        reps = other.reps
        distanceM = other.distanceM
        durationS = other.durationS
    }

    /// Fills only the fields that are still empty.
    mutating func fillMissing(from other: WorkoutSet) {
        if weightKg == nil { weightKg = other.weightKg }
        if reps == nil { reps = other.reps }
        if distanceM == nil { distanceM = other.distanceM }
        if durationS == nil { durationS = other.durationS }
    }
}

enum WorkoutError: LocalizedError, Equatable {
    case alreadyRunning
    case noCompletedSets
    case notFound

    var errorDescription: String? {
        switch self {
        case .alreadyRunning: return "A workout is already running."
        case .noCompletedSets: return "Tick at least one set before saving."
        case .notFound: return "That workout no longer exists."
        }
    }
}

func newID() -> String { UUID().uuidString.lowercased() }
