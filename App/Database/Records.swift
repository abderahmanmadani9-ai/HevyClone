import Foundation
import GRDB

// Record types mirror replica/schema.sql. CodingKeys spell the snake_case column names out,
// so nothing depends on automatic key conversion. Columns a type leaves out keep their SQL default.

enum ThemeSetting: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case system, light, dark
}

enum PreviousValuesSource: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case any
    case sameRoutine = "same_routine"
}

enum Sex: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case male, female, other
}

enum SoundVolume: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    case off, low, normal, high
}

/// One step of the warm-up formula: a share of the working weight for some reps.
struct WarmupStep: Codable, Hashable {
    var percent: Double
    var reps: Int
}

struct AppSettings: Codable, FetchableRecord, PersistableRecord, Hashable {
    static let databaseTableName = "settings"

    var id: Int = 1
    var weightUnit: WeightUnit
    var distanceUnit: DistanceUnit
    /// Calendar.weekday of the first day of the week (1 = Sunday, 2 = Monday).
    var firstDayOfWeek: Int = 2
    var theme: ThemeSetting = .dark
    var defaultRestSeconds: Int?
    var previousValuesSource: PreviousValuesSource = .any
    var rpeEnabled: Bool = false
    var plateCalculatorEnabled: Bool = true
    var warmupCalculatorEnabled: Bool = true
    var warmupFormula: String = AppSettings.defaultWarmupFormula
    var plateRoundingKg: Double = 2.5
    var dumbbellRoundingKg: Double = 2
    var barWeightKg: Double = 20
    var availablePlatesKg: String = "[25,20,15,10,5,2.5,1.25]"
    var includeWarmupsInStats: Bool
    var keepAwake: Bool
    var smartSupersetScroll: Bool = true
    var inlineTimer: Bool = true
    var livePrEnabled: Bool = true
    var soundVolume: SoundVolume = .normal
    var onboardedAt: Date?
    var heightCm: Double?
    var birthYear: Int?
    var sex: Sex?
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, theme
        case weightUnit = "weight_unit"
        case distanceUnit = "distance_unit"
        case firstDayOfWeek = "first_day_of_week"
        case defaultRestSeconds = "default_rest_seconds"
        case previousValuesSource = "previous_values_source"
        case rpeEnabled = "rpe_enabled"
        case plateCalculatorEnabled = "plate_calculator_enabled"
        case warmupCalculatorEnabled = "warmup_calculator_enabled"
        case warmupFormula = "warmup_formula"
        case plateRoundingKg = "plate_rounding_kg"
        case dumbbellRoundingKg = "dumbbell_rounding_kg"
        case barWeightKg = "bar_weight_kg"
        case availablePlatesKg = "available_plates_kg"
        case includeWarmupsInStats = "include_warmups_in_stats"
        case keepAwake = "keep_awake"
        case smartSupersetScroll = "smart_superset_scroll"
        case inlineTimer = "inline_timer"
        case livePrEnabled = "live_pr_enabled"
        case soundVolume = "sound_volume"
        case onboardedAt = "onboarded_at"
        case heightCm = "height_cm"
        case birthYear = "birth_year"
        case sex
        case updatedAt = "updated_at"
    }

    static let defaultWarmupFormula = #"[{"percent":40,"reps":10},{"percent":60,"reps":5},{"percent":80,"reps":3}]"#

    static let defaults = AppSettings(weightUnit: .kg, distanceUnit: .km, defaultRestSeconds: 90,
                                      includeWarmupsInStats: false, keepAwake: true, updatedAt: Date())

    var warmupSteps: [WarmupStep] {
        get {
            (try? JSONDecoder().decode([WarmupStep].self, from: Data(warmupFormula.utf8)))
                ?? (try? JSONDecoder().decode([WarmupStep].self, from: Data(Self.defaultWarmupFormula.utf8))) ?? []
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let text = String(data: data, encoding: .utf8) {
                warmupFormula = text
            }
        }
    }

    /// Plates available per side, heaviest first, in kg.
    var plates: [Double] {
        get {
            ((try? JSONDecoder().decode([Double].self, from: Data(availablePlatesKg.utf8))) ?? [25, 20, 15, 10, 5, 2.5, 1.25])
                .sorted(by: >)
        }
        set {
            if let data = try? JSONEncoder().encode(newValue.sorted(by: >)), let text = String(data: data, encoding: .utf8) {
                availablePlatesKg = text
            }
        }
    }

    var age: Int? {
        birthYear.map { Calendar.current.component(.year, from: Date()) - $0 }
    }

    var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = firstDayOfWeek
        return c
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
    /// The user's own photo (file name in Application Support/ExercisePhotos); nil = bundled photo or icon.
    var imagePath: String? = nil
    var pinnedNote: String?
    var restSeconds: Int?
    var archivedAt: Date?
    var searchKey: String
    var createdAt: Date
    var updatedAt: Date
    /// How the typed weight becomes the scored load (ranked catalogue; custom exercises: total).
    var weightInputMode: WeightInputMode = .total
    var bwMultiplier: Double = 0
    /// Scored against the strength standards (built-in catalogue exercises only).
    var isRanked: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, title, type, equipment, instructions
        case weightInputMode = "weight_input_mode"
        case bwMultiplier = "bw_multiplier"
        case isRanked = "is_ranked"
        case primaryMuscle = "primary_muscle"
        case isCustom = "is_custom"
        case pinnedNote = "pinned_note"
        case imagePath = "image_path"
        case restSeconds = "rest_seconds"
        case archivedAt = "archived_at"
        case searchKey = "search_key"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var loadProfile: LoadProfile { LoadProfile(mode: weightInputMode, bwMultiplier: bwMultiplier) }

    /// Rest timer for a new set of this exercise: the one you chose by hand (0 = off), else the
    /// catalogue's default for ranked exercises, else the app default.
    func defaultRest(_ settings: AppSettings?) -> Int? {
        restSeconds ?? catalogEntry?.defaultRestSeconds ?? settings?.defaultRestSeconds
    }

    /// Standards and muscles when this is a ranked catalogue exercise.
    var catalogEntry: StrengthCatalog.Entry? {
        isRanked ? StrengthCatalog.shared.entry(id) : nil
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
    /// Body weight confirmed when the workout was saved; ranked scores of this workout use it.
    var bodyweightKg: Double? = nil

    enum CodingKeys: String, CodingKey {
        case id, title
        case bodyweightKg = "bodyweight_kg"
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
        case .alreadyRunning: return String(localized: "A workout is already running.")
        case .noCompletedSets: return String(localized: "Tick at least one set before saving.")
        case .notFound: return String(localized: "That workout no longer exists.")
        }
    }
}

func newID() -> String { UUID().uuidString.lowercased() }
