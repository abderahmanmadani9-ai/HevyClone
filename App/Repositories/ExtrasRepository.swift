import Foundation
import GRDB

// Should-have features: supersets, warm-up sets, start time, past workouts, the post-save summary,
// calendar, statistics, CSV export and ordering of folders and routines.

// MARK: - Supersets, warm-ups, start time

extension AppDatabase {
    /// Puts an exercise in a superset with another one (joining the other's superset if it has one)
    /// and moves it right after the last member, so a superset always sits together.
    func joinSuperset(_ exerciseId: String, with otherId: String) throws {
        try writer.write { db in
            guard var a = try WorkoutExercise.fetchOne(db, key: exerciseId),
                  var b = try WorkoutExercise.fetchOne(db, key: otherId), a.workoutId == b.workoutId, a.id != b.id else { return }
            let next = (try Int.fetchOne(db, sql: "SELECT MAX(superset_group) FROM workout_exercise WHERE workout_id = ?",
                                         arguments: [a.workoutId]) ?? 0) + 1
            let group = b.supersetGroup ?? a.supersetGroup ?? next
            if let old = a.supersetGroup, old != group { try Self.dissolveIfAlone(db, workoutId: a.workoutId, group: old, leaving: a.id) }
            a.supersetGroup = group
            b.supersetGroup = group
            try a.update(db)
            try b.update(db)
            var items = try WorkoutExercise.filter(Column("workout_id") == a.workoutId).order(Column("position")).fetchAll(db)
            if let from = items.firstIndex(where: { $0.id == a.id }) {
                let moving = items.remove(at: from)
                let lastMember = items.lastIndex { $0.supersetGroup == group } ?? (items.count - 1)
                items.insert(moving, at: lastMember + 1)
            }
            for (i, var e) in items.enumerated() where e.position != i {
                e.position = i
                try e.update(db)
            }
            try Self.touch(db, a.workoutId)
        }
    }

    func leaveSuperset(_ exerciseId: String) throws {
        try writer.write { db in
            guard var a = try WorkoutExercise.fetchOne(db, key: exerciseId), let group = a.supersetGroup else { return }
            a.supersetGroup = nil
            try a.update(db)
            try Self.dissolveIfAlone(db, workoutId: a.workoutId, group: group, leaving: a.id)
        }
    }

    /// A superset of one is no superset: clear the last member's group.
    private static func dissolveIfAlone(_ db: Database, workoutId: String, group: Int, leaving: String) throws {
        let members = try WorkoutExercise.filter(Column("workout_id") == workoutId && Column("superset_group") == group
                                                 && Column("id") != leaving).fetchAll(db)
        if members.count == 1, var only = members.first {
            only.supersetGroup = nil
            try only.update(db)
        }
    }

    /// Inserts warm-up sets (weights in kg) at the top of an exercise.
    func insertWarmups(_ sets: [WarmupMath.WarmupSet], into exerciseId: String) throws {
        guard !sets.isEmpty else { return }
        try writer.write { db in
            try db.execute(sql: "UPDATE workout_set SET position = position + ? WHERE workout_exercise_id = ?",
                           arguments: [sets.count, exerciseId])
            for (i, s) in sets.enumerated() {
                try WorkoutSet(id: newID(), workoutExerciseId: exerciseId, position: i, type: .warmup,
                               weightKg: s.weight, reps: s.reps).insert(db)
            }
        }
    }

    /// Moves the start of a running workout (when you forgot to start it on time).
    func setStartTime(_ start: Date, workoutId: String) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE workout SET start_time = ?, updated_at = ? WHERE id = ? AND (end_time IS NULL OR end_time >= ?)",
                           arguments: [min(start, Date()), Date(), workoutId, min(start, Date())])
        }
    }

    /// An empty finished workout on a past day, to be filled in the editor (F11).
    func createPastWorkout(on day: Date, calendar: Calendar = .current) throws -> Workout {
        try writer.write { db in
            let now = Date()
            var start = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
            if start > now { start = now.addingTimeInterval(-3600) }
            let w = Workout(id: newID(), routineId: nil, title: Self.defaultTitle(for: start), notes: nil,
                            startTime: start, endTime: start.addingTimeInterval(3600), isInProgress: false,
                            pausedSeconds: 0, restEndsAt: nil, restExerciseId: nil, createdAt: now, updatedAt: now)
            try w.insert(db)
            return w
        }
    }

    /// Finished workouts with no exercise left (e.g. a past workout abandoned mid-entry).
    static func deleteEmptyFinishedWorkouts(_ db: Database) throws {
        try db.execute(sql: """
            DELETE FROM workout WHERE is_in_progress = 0
            AND id NOT IN (SELECT DISTINCT workout_id FROM workout_exercise)
            """)
    }
}

// MARK: - Summary after saving (S15)

struct WorkoutSummary: Identifiable, Hashable {
    struct RecordLine: Hashable {
        let exercise: String
        let kind: RecordKind
        let reps: Int
        let value: Double
    }

    let id: String
    let title: String
    let ordinal: Int
    let streakWeeks: Int
    let durationSeconds: Int
    let volumeKg: Double
    let setCount: Int
    let records: [RecordLine]
    /// Sets per muscle (secondary muscles count half), largest first.
    let muscles: [(muscle: Muscle, sets: Double)]

    static func == (a: WorkoutSummary, b: WorkoutSummary) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

extension AppDatabase {
    func workoutSummary(id: String) throws -> WorkoutSummary? {
        try writer.read { db in
            guard let w = try Workout.fetchOne(db, key: id) else { return nil }
            let settings = try AppSettings.fetchOne(db, key: 1) ?? .defaults
            let bundle = try Self.bundle(db, workout: w, withPrevious: false)
            let ordinal = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM workout WHERE is_in_progress = 0 AND start_time <= ?",
                                           arguments: [w.startTime]) ?? 1
            let dates = try Date.fetchAll(db, sql: "SELECT start_time FROM workout WHERE is_in_progress = 0")
            let records = try Row.fetchAll(db, sql: """
                SELECT t.title, p.kind, p.reps, p.value FROM personal_record p
                JOIN exercise_template t ON t.id = p.exercise_template_id
                WHERE p.workout_id = ? ORDER BY t.title
                """, arguments: [id]).map { row -> WorkoutSummary.RecordLine in
                    WorkoutSummary.RecordLine(exercise: row["title"], kind: row["kind"], reps: row["reps"], value: row["value"])
                }
            let secondary = try Self.secondaryMuscles(db)
            var muscles: [Muscle: Double] = [:]
            for e in bundle.exercises {
                let n = Double(Metrics.countedSets(e.sets, includeWarmups: settings.includeWarmupsInStats))
                guard n > 0 else { continue }
                muscles[e.template.primaryMuscle, default: 0] += n
                for m in secondary[e.template.id] ?? [] { muscles[m, default: 0] += n / 2 }
            }
            return WorkoutSummary(
                id: id, title: w.title, ordinal: ordinal,
                streakWeeks: Streak.weeks(dates, calendar: settings.calendar),
                durationSeconds: w.elapsedSeconds(),
                volumeKg: Metrics.volume(of: bundle.allSets, includeWarmups: settings.includeWarmupsInStats),
                setCount: Metrics.countedSets(bundle.allSets, includeWarmups: settings.includeWarmupsInStats),
                records: records,
                muscles: muscles.map { (muscle: $0.key, sets: $0.value) }.sorted { $0.sets > $1.sets })
        }
    }

    static func secondaryMuscles(_ db: Database) throws -> [String: [Muscle]] {
        var out: [String: [Muscle]] = [:]
        for row in try Row.fetchAll(db, sql: "SELECT exercise_template_id, muscle FROM exercise_secondary_muscle") {
            let id: String = row["exercise_template_id"]
            let m: Muscle = row["muscle"]
            out[id, default: []].append(m)
        }
        return out
    }
}

// MARK: - Calendar (S18)

struct CalendarEntry: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
}

extension AppDatabase {
    func calendarEntries() throws -> [CalendarEntry] {
        try writer.read { db in
            try Row.fetchAll(db, sql: "SELECT id, title, start_time FROM workout WHERE is_in_progress = 0 ORDER BY start_time")
                .map { CalendarEntry(id: $0["id"], title: $0["title"], start: $0["start_time"]) }
        }
    }
}

// MARK: - Statistics (S20)

/// One exercise in one finished workout, aggregated.
struct StatsEntry: Hashable {
    let workoutId: String
    let date: Date
    let durationSeconds: Int
    let templateId: String
    let title: String
    let primary: Muscle
    let secondary: [Muscle]
    let sets: Int
    let volumeKg: Double
}

extension AppDatabase {
    func statsEntries(since: Date?) throws -> [StatsEntry] {
        try writer.read { db in
            let include = try AppSettings.fetchOne(db, key: 1)?.includeWarmupsInStats ?? false
            let secondary = try Self.secondaryMuscles(db)
            return try Row.fetchAll(db, sql: """
                SELECT w.id AS wid, w.start_time, w.end_time, w.paused_seconds,
                       e.exercise_template_id AS tid, t.title, t.primary_muscle,
                       COUNT(s.id) AS sets,
                       SUM(CASE WHEN s.weight_kg > 0 AND s.reps > 0 THEN s.weight_kg * s.reps ELSE 0 END) AS volume
                FROM workout w
                JOIN workout_exercise e ON e.workout_id = w.id
                JOIN exercise_template t ON t.id = e.exercise_template_id
                JOIN workout_set s ON s.workout_exercise_id = e.id
                WHERE w.is_in_progress = 0 AND s.completed = 1 AND (? OR s.type != 'warmup')
                  AND (? IS NULL OR w.start_time >= ?)
                GROUP BY w.id, e.id
                ORDER BY w.start_time
                """, arguments: [include, since, since]).map { row in
                let start: Date = row["start_time"]
                let end: Date? = row["end_time"]
                let paused: Int = row["paused_seconds"]
                let tid: String = row["tid"]
                return StatsEntry(workoutId: row["wid"], date: start,
                                  durationSeconds: max(0, Int((end ?? start).timeIntervalSince(start)) - paused),
                                  templateId: tid, title: row["title"], primary: row["primary_muscle"],
                                  secondary: secondary[tid] ?? [], sets: row["sets"], volumeKg: row["volume"] ?? 0)
            }
        }
    }
}

// MARK: - Export (F14)

extension AppDatabase {
    /// Writes every logged set of every finished workout to a CSV file and returns its URL.
    /// One row per completed set, in Forge's own format (default), or laid out like a Hevy or a
    /// Strong export so other apps (and this one) can read it back.
    func exportCSV(settings: AppSettings, format: CSVExportFormat = .forge) throws -> URL {
        let rows = try writer.read { db in
            try Row.fetchAll(db, sql: """
                SELECT w.title AS workout, w.start_time, w.end_time, w.description AS workout_notes,
                       t.title AS exercise, e.notes AS exercise_notes, e.superset_group, s.position, s.type,
                       s.weight_kg, s.reps, s.distance_m, s.duration_s, s.rpe
                FROM workout w
                JOIN workout_exercise e ON e.workout_id = w.id
                JOIN exercise_template t ON t.id = e.exercise_template_id
                JOIN workout_set s ON s.workout_exercise_id = e.id
                WHERE w.is_in_progress = 0 AND s.completed = 1
                ORDER BY w.start_time, e.position, s.position
                """)
        }
        let unit = settings.weightUnit
        let distance = settings.distanceUnit
        var lines: [String]
        switch format {
        case .forge:
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            iso.timeZone = .current
            lines = [CSV.line(["workout", "start", "end", "exercise", "set", "set_type", "weight_\(unit.label)",
                               "reps", "distance_m", "duration_s", "rpe", "exercise_notes", "workout_notes"])]
            for row in rows {
                let start: Date = row["start_time"]
                let end: Date? = row["end_time"]
                let weight: Double? = row["weight_kg"]
                let reps: Int? = row["reps"]
                let dist: Double? = row["distance_m"]
                let duration: Int? = row["duration_s"]
                let rpe: Double? = row["rpe"]
                let position: Int = row["position"]
                lines.append(CSV.line([
                    row["workout"], iso.string(from: start), end.map { iso.string(from: $0) } ?? "",
                    row["exercise"], String(position + 1), row["type"],
                    weight.map { String(format: "%.2f", unit.fromKg($0)) } ?? "",
                    reps.map { String($0) } ?? "", dist.map { String(format: "%.0f", $0) } ?? "",
                    duration.map { String($0) } ?? "", rpe.map { String($0) } ?? "",
                    (row["exercise_notes"] as String?) ?? "", (row["workout_notes"] as String?) ?? "",
                ]))
            }
        case .hevy:
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "d MMM yyyy, HH:mm"
            let weightColumn = unit == .kg ? "weight_kg" : "weight_lbs"
            let distanceColumn = distance == .km ? "distance_km" : "distance_miles"
            lines = [CSV.line(["title", "start_time", "end_time", "description", "exercise_title", "superset_id",
                               "exercise_notes", "set_index", "set_type", weightColumn, "reps", distanceColumn,
                               "duration_seconds", "rpe"])]
            for row in rows {
                let start: Date = row["start_time"]
                let end: Date? = row["end_time"]
                let weight: Double? = row["weight_kg"]
                let reps: Int? = row["reps"]
                let dist: Double? = row["distance_m"]
                let duration: Int? = row["duration_s"]
                let rpe: Double? = row["rpe"]
                let superset: Int? = row["superset_group"]
                let position: Int = row["position"]
                lines.append(CSV.line([
                    row["workout"], f.string(from: start), end.map { f.string(from: $0) } ?? "",
                    (row["workout_notes"] as String?) ?? "", row["exercise"], superset.map { String($0) } ?? "",
                    (row["exercise_notes"] as String?) ?? "", String(position), row["type"],
                    weight.map { String(format: "%.2f", unit.fromKg($0)) } ?? "",
                    reps.map { String($0) } ?? "",
                    dist.map { String(format: "%.3f", distance.fromMetres($0)) } ?? "",
                    duration.map { String($0) } ?? "", rpe.map { String($0) } ?? "",
                ]))
            }
        case .strong:
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss"
            // "Weight" is kg like Strong's metric export; pounds get a labelled column so imports convert back.
            lines = [CSV.line(["Date", "Workout Name", "Duration", "Exercise Name", "Set Order",
                               unit == .kg ? "Weight" : "Weight (lbs)", "Reps",
                               "Distance", "Seconds", "Notes", "Workout Notes", "RPE"])]
            var workingNumber: [String: Int] = [:]
            for row in rows {
                let start: Date = row["start_time"]
                let end: Date? = row["end_time"]
                let weight: Double? = row["weight_kg"]
                let reps: Int? = row["reps"]
                let dist: Double? = row["distance_m"]
                let duration: Int? = row["duration_s"]
                let rpe: Double? = row["rpe"]
                let type: String = row["type"]
                let exercise: String = row["exercise"]
                let key = "\(start.timeIntervalSince1970)|\(exercise)"
                let order: String
                switch type {
                case "warmup": order = "W"
                case "dropset": order = "D"
                case "failure": order = "F"
                default:
                    workingNumber[key, default: 0] += 1
                    order = String(workingNumber[key] ?? 1)
                }
                let minutes = max(0, Int((end ?? start).timeIntervalSince(start) / 60))
                lines.append(CSV.line([
                    f.string(from: start), row["workout"], "\(minutes / 60)h \(minutes % 60)m", exercise, order,
                    weight.map { String(format: "%.2f", unit.fromKg($0)) } ?? "",
                    reps.map { String($0) } ?? "",
                    dist.map { String(format: "%.3f", $0 / 1000) } ?? "",
                    duration.map { String($0) } ?? "",
                    (row["exercise_notes"] as String?) ?? "", (row["workout_notes"] as String?) ?? "",
                    rpe.map { String($0) } ?? "",
                ]))
            }
        }
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("forge-\(format.fileTag)-\(day).csv")
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

/// Layout of an exported CSV.
enum CSVExportFormat: CaseIterable, Hashable {
    case forge, hevy, strong

    var title: String {
        switch self {
        case .forge: return String(localized: "Forge CSV")
        case .hevy: return String(localized: "Hevy-style CSV")
        case .strong: return String(localized: "Strong-style CSV")
        }
    }

    var fileTag: String {
        switch self {
        case .forge: return "workouts"
        case .hevy: return "hevy"
        case .strong: return "strong"
        }
    }
}

// MARK: - Ordering folders and routines

extension AppDatabase {
    func moveFolder(id: String, by offset: Int) throws {
        try writer.write { db in
            var folders = try RoutineFolder.order(Column("position"), Column("title")).fetchAll(db)
            guard let from = folders.firstIndex(where: { $0.id == id }), folders.indices.contains(from + offset) else { return }
            folders.swapAt(from, from + offset)
            for (i, var f) in folders.enumerated() where f.position != i {
                f.position = i
                try f.update(db)
            }
        }
    }

    /// Moves a routine up or down among the routines of its folder.
    func moveRoutine(id: String, by offset: Int) throws {
        try writer.write { db in
            guard let r = try Routine.fetchOne(db, key: id) else { return }
            var siblings = try Routine
                .filter(r.folderId == nil ? Column("folder_id") == nil : Column("folder_id") == r.folderId)
                .order(Column("position"), Column("title")).fetchAll(db)
            guard let from = siblings.firstIndex(where: { $0.id == id }), siblings.indices.contains(from + offset) else { return }
            siblings.swapAt(from, from + offset)
            for (i, var s) in siblings.enumerated() where s.position != i {
                s.position = i
                try s.update(db)
            }
        }
    }
}
