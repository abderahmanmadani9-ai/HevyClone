import Foundation
import GRDB

// The in-progress workout (S06, S14) and finished workouts (S16, S17).
// Architecture: Workouts.*, History.*, Settings.*

/// One exercise of a workout with its template, its sets and last session's sets.
struct WorkoutExerciseBundle: Identifiable, Hashable {
    var item: WorkoutExercise
    var template: ExerciseTemplate
    var sets: [WorkoutSet]
    /// Completed sets of the last finished workout that had this exercise (for the PREVIOUS column).
    var previous: [WorkoutSet]
    var id: String { item.id }
}

struct WorkoutBundle: Hashable {
    var workout: Workout
    var exercises: [WorkoutExerciseBundle]

    var allSets: [WorkoutSet] { exercises.flatMap(\.sets) }
}

/// A row of the history list.
struct WorkoutCard: Identifiable, Hashable {
    let id: String
    let title: String
    let startTime: Date
    let durationSeconds: Int
    let volumeKg: Double
    let setCount: Int
    let exerciseNames: [String]
}

// MARK: - Settings

extension AppDatabase {
    func settings() throws -> AppSettings {
        try writer.read { db in
            guard let s = try AppSettings.fetchOne(db, key: 1) else { throw WorkoutError.notFound }
            return s
        }
    }

    func saveSettings(_ settings: AppSettings) throws {
        var s = settings
        s.updatedAt = Date()
        try writer.write { db in try s.update(db) }
    }
}

// MARK: - Active workout

extension AppDatabase {
    func activeWorkout() throws -> WorkoutBundle? {
        try writer.read { db in
            guard let w = try Workout.filter(Column("is_in_progress") == true).fetchOne(db) else { return nil }
            return try Self.bundle(db, workout: w, withPrevious: true)
        }
    }

    func startEmptyWorkout(at start: Date = Date(), title: String = "") throws -> Workout {
        do {
            return try writer.write { db in
                if try Workout.filter(Column("is_in_progress") == true).fetchCount(db) > 0 {
                    throw WorkoutError.alreadyRunning
                }
                let now = Date()
                let w = Workout(id: newID(), routineId: nil, title: title, notes: nil, startTime: start,
                                endTime: nil, isInProgress: true, pausedSeconds: 0, restEndsAt: nil,
                                restExerciseId: nil, createdAt: now, updatedAt: now)
                try w.insert(db)
                return w
            }
        } catch let error as DatabaseError where error.resultCode == .SQLITE_CONSTRAINT {
            // Two starts at the same instant: the partial unique index kept only one.
            throw WorkoutError.alreadyRunning
        }
    }

    func addExercises(_ templateIds: [String], to workoutId: String) throws {
        try writer.write { db in
            let settings = try AppSettings.fetchOne(db, key: 1)
            var position = (try Int.fetchOne(db, sql: "SELECT MAX(position) FROM workout_exercise WHERE workout_id = ?",
                                              arguments: [workoutId]) ?? -1) + 1
            for templateId in templateIds {
                guard let template = try ExerciseTemplate.fetchOne(db, key: templateId) else { continue }
                let item = WorkoutExercise(id: newID(), workoutId: workoutId, exerciseTemplateId: templateId,
                                           position: position, supersetGroup: nil,
                                           restSeconds: template.restSeconds ?? settings?.defaultRestSeconds,
                                           notes: nil)
                try item.insert(db)
                try Self.insertStartingSets(db, for: item)
                position += 1
            }
            try Self.touch(db, workoutId)
        }
    }

    func replaceExercise(_ exerciseId: String, with templateId: String) throws {
        try writer.write { db in
            guard var item = try WorkoutExercise.fetchOne(db, key: exerciseId),
                  let template = try ExerciseTemplate.fetchOne(db, key: templateId) else { return }
            let settings = try AppSettings.fetchOne(db, key: 1)
            try WorkoutSet.filter(Column("workout_exercise_id") == exerciseId).deleteAll(db)
            item.exerciseTemplateId = templateId
            item.restSeconds = template.restSeconds ?? settings?.defaultRestSeconds
            try item.update(db)
            try Self.insertStartingSets(db, for: item)
            try Self.touch(db, item.workoutId)
        }
    }

    func removeExercise(_ exerciseId: String) throws {
        try writer.write { db in
            guard let item = try WorkoutExercise.fetchOne(db, key: exerciseId) else { return }
            try item.delete(db)
            try Self.renumberExercises(db, workoutId: item.workoutId)
            try Self.touch(db, item.workoutId)
        }
    }

    /// Moves an exercise up (-1) or down (+1) in the workout.
    func moveExercise(_ exerciseId: String, by offset: Int) throws {
        try writer.write { db in
            guard let item = try WorkoutExercise.fetchOne(db, key: exerciseId) else { return }
            var items = try WorkoutExercise.filter(Column("workout_id") == item.workoutId)
                .order(Column("position")).fetchAll(db)
            guard let from = items.firstIndex(where: { $0.id == exerciseId }) else { return }
            let to = from + offset
            guard items.indices.contains(to) else { return }
            items.swapAt(from, to)
            for (i, var e) in items.enumerated() where e.position != i {
                e.position = i
                try e.update(db)
            }
            try Self.touch(db, item.workoutId)
        }
    }

    func saveExercise(_ item: WorkoutExercise) throws {
        try writer.write { db in
            try item.update(db)
            try Self.touch(db, item.workoutId)
        }
    }

    /// Remembers a rest time chosen by hand for this exercise, for next time.
    func rememberRest(_ seconds: Int?, forTemplate templateId: String) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE exercise_template SET rest_seconds = ?, updated_at = ? WHERE id = ?",
                           arguments: [seconds ?? 0, Date(), templateId])
        }
    }

    @discardableResult
    func addSet(to exerciseId: String) throws -> WorkoutSet {
        try writer.write { db in
            let position = (try Int.fetchOne(db, sql: "SELECT MAX(position) FROM workout_set WHERE workout_exercise_id = ?",
                                              arguments: [exerciseId]) ?? -1) + 1
            let set = WorkoutSet(id: newID(), workoutExerciseId: exerciseId, position: position)
            try set.insert(db)
            return set
        }
    }

    func saveSet(_ set: WorkoutSet) throws {
        try writer.write { db in try set.update(db) }
    }

    func deleteSet(_ setId: String) throws {
        try writer.write { db in _ = try WorkoutSet.deleteOne(db, key: setId) }
    }

    /// Persists the running rest timer so it survives the app being closed.
    func saveRest(workoutId: String, endsAt: Date?, exerciseId: String?) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE workout SET rest_ends_at = ?, rest_exercise_id = ?, updated_at = ? WHERE id = ?",
                           arguments: [endsAt, exerciseId, Date(), workoutId])
        }
    }

    /// Saves the workout: drops unticked sets and empty exercises, closes it.
    func finishWorkout(id: String, title: String, notes: String?, start: Date, end: Date) throws {
        try writer.write { db in
            guard var w = try Workout.fetchOne(db, key: id) else { throw WorkoutError.notFound }
            let completed = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM workout_set s
                JOIN workout_exercise e ON e.id = s.workout_exercise_id
                WHERE e.workout_id = ? AND s.completed = 1
                """, arguments: [id]) ?? 0
            guard completed > 0 else { throw WorkoutError.noCompletedSets }
            try db.execute(sql: """
                DELETE FROM workout_set WHERE completed = 0
                AND workout_exercise_id IN (SELECT id FROM workout_exercise WHERE workout_id = ?)
                """, arguments: [id])
            try db.execute(sql: """
                DELETE FROM workout_exercise WHERE workout_id = ?
                AND id NOT IN (SELECT workout_exercise_id FROM workout_set)
                """, arguments: [id])
            try Self.renumberExercises(db, workoutId: id)
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            w.title = trimmed.isEmpty ? Self.defaultTitle(for: start) : trimmed
            let n = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
            w.notes = (n?.isEmpty ?? true) ? nil : n
            w.startTime = start
            w.endTime = max(end, start)
            w.pausedSeconds = 0
            w.isInProgress = false
            w.restEndsAt = nil
            w.restExerciseId = nil
            w.updatedAt = Date()
            try w.update(db)
        }
    }

    func discardWorkout(id: String) throws {
        try writer.write { db in _ = try Workout.deleteOne(db, key: id) }
    }

    /// "Morning workout", "Evening workout"... used when the title is left empty.
    static func defaultTitle(for date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: return "Morning workout"
        case 12..<17: return "Afternoon workout"
        case 17..<22: return "Evening workout"
        default: return "Night workout"
        }
    }
}

// MARK: - History

extension AppDatabase {
    func finishedWorkouts(limit: Int = 500) throws -> [WorkoutCard] {
        try writer.read { db in
            let includeWarmups = try AppSettings.fetchOne(db, key: 1)?.includeWarmupsInStats ?? false
            let rows = try Row.fetchAll(db, sql: """
                SELECT w.id, w.title, w.start_time, w.end_time, w.paused_seconds,
                  (SELECT COUNT(*) FROM workout_set s JOIN workout_exercise e ON e.id = s.workout_exercise_id
                     WHERE e.workout_id = w.id AND s.completed = 1 AND (? OR s.type != 'warmup')) AS set_count,
                  (SELECT COALESCE(SUM(s.weight_kg * s.reps), 0) FROM workout_set s
                     JOIN workout_exercise e ON e.id = s.workout_exercise_id
                     WHERE e.workout_id = w.id AND s.completed = 1 AND (? OR s.type != 'warmup')
                       AND s.weight_kg > 0 AND s.reps > 0) AS volume
                FROM workout w
                WHERE w.is_in_progress = 0
                ORDER BY w.start_time DESC
                LIMIT ?
                """, arguments: [includeWarmups, includeWarmups, limit])
            let ids: [String] = rows.map { $0["id"] }
            let items = try WorkoutExercise.filter(ids.contains(Column("workout_id")))
                .order(Column("position")).fetchAll(db)
            let templates = try ExerciseTemplate.fetchAll(db, keys: Set(items.map(\.exerciseTemplateId)))
            let titleById = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0.title) })
            let names = Dictionary(grouping: items, by: \.workoutId)
                .mapValues { $0.compactMap { titleById[$0.exerciseTemplateId] } }
            return rows.map { row in
                let id: String = row["id"]
                let start: Date = row["start_time"]
                let end: Date? = row["end_time"]
                let paused: Int = row["paused_seconds"]
                return WorkoutCard(
                    id: id, title: row["title"], startTime: start,
                    durationSeconds: max(0, Int((end ?? start).timeIntervalSince(start)) - paused),
                    volumeKg: row["volume"], setCount: row["set_count"],
                    exerciseNames: names[id] ?? [])
            }
        }
    }

    func workoutDetail(id: String) throws -> WorkoutBundle? {
        try writer.read { db in
            guard let w = try Workout.fetchOne(db, key: id) else { return nil }
            return try Self.bundle(db, workout: w, withPrevious: false)
        }
    }

    func deleteWorkout(id: String) throws {
        try writer.write { db in _ = try Workout.deleteOne(db, key: id) }
    }

    func finishedWorkoutCount() throws -> Int {
        try writer.read { db in try Workout.filter(Column("is_in_progress") == false).fetchCount(db) }
    }
}

// MARK: - Helpers (run inside a read or write)

extension AppDatabase {
    static func bundle(_ db: Database, workout: Workout, withPrevious: Bool) throws -> WorkoutBundle {
        let items = try WorkoutExercise.filter(Column("workout_id") == workout.id)
            .order(Column("position")).fetchAll(db)
        let templates = try ExerciseTemplate.fetchAll(db, keys: Set(items.map(\.exerciseTemplateId)))
        let templateById = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0) })
        let sets = try WorkoutSet.filter(items.map(\.id).contains(Column("workout_exercise_id")))
            .order(Column("position")).fetchAll(db)
        let setsByExercise = Dictionary(grouping: sets, by: \.workoutExerciseId)
        var exercises: [WorkoutExerciseBundle] = []
        for item in items {
            guard let template = templateById[item.exerciseTemplateId] else { continue }
            let previous = try withPrevious
                ? previousSets(db, templateId: template.id, excludingWorkout: workout.id)
                : []
            exercises.append(WorkoutExerciseBundle(item: item, template: template,
                                                   sets: setsByExercise[item.id] ?? [], previous: previous))
        }
        return WorkoutBundle(workout: workout, exercises: exercises)
    }

    /// Completed sets of the most recent finished workout containing this exercise.
    static func previousSets(_ db: Database, templateId: String, excludingWorkout: String? = nil) throws -> [WorkoutSet] {
        try WorkoutSet.fetchAll(db, sql: """
            SELECT s.* FROM workout_set s
            WHERE s.completed = 1 AND s.workout_exercise_id = (
                SELECT e.id FROM workout_exercise e
                JOIN workout w ON w.id = e.workout_id
                WHERE e.exercise_template_id = ? AND w.is_in_progress = 0 AND w.id != ?
                ORDER BY w.start_time DESC, e.position ASC
                LIMIT 1)
            ORDER BY s.position
            """, arguments: [templateId, excludingWorkout ?? ""])
    }

    /// New exercise in a workout: as many sets as last time, same set types, values empty
    /// (the PREVIOUS column shows last time's numbers). One normal set if never done.
    static func insertStartingSets(_ db: Database, for item: WorkoutExercise) throws {
        let previous = try previousSets(db, templateId: item.exerciseTemplateId, excludingWorkout: item.workoutId)
        let types = previous.isEmpty ? [SetType.normal] : previous.map(\.type)
        for (i, type) in types.enumerated() {
            try WorkoutSet(id: newID(), workoutExerciseId: item.id, position: i, type: type).insert(db)
        }
    }

    static func renumberExercises(_ db: Database, workoutId: String) throws {
        let items = try WorkoutExercise.filter(Column("workout_id") == workoutId).order(Column("position")).fetchAll(db)
        for (i, var e) in items.enumerated() where e.position != i {
            e.position = i
            try e.update(db)
        }
    }

    static func touch(_ db: Database, _ workoutId: String) throws {
        try db.execute(sql: "UPDATE workout SET updated_at = ? WHERE id = ?", arguments: [Date(), workoutId])
    }
}
