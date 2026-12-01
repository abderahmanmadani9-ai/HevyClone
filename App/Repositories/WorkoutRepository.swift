import Foundation
import GRDB

// The in-progress workout (S06, S14), finished workouts (S16, S17) and their editing (F09).
// Architecture: Workouts.*, History.*, Settings.*

/// One exercise of a workout with its template, its sets and last session's sets.
struct WorkoutExerciseBundle: Identifiable, Hashable {
    var item: WorkoutExercise
    var template: ExerciseTemplate
    var sets: [WorkoutSet]
    /// Completed sets of the last earlier finished workout that had this exercise (PREVIOUS column).
    var previous: [WorkoutSet]
    var id: String { item.id }
}

struct WorkoutBundle: Hashable {
    var workout: Workout
    var exercises: [WorkoutExerciseBundle]

    var allSets: [WorkoutSet] { exercises.flatMap(\.sets) }
    var templateIds: Set<String> { Set(exercises.map(\.template.id)) }
}

/// A row of the history list.
struct WorkoutCard: Identifiable, Hashable {
    let id: String
    let title: String
    let startTime: Date
    let durationSeconds: Int
    let volumeKg: Double
    let setCount: Int
    let recordCount: Int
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

// MARK: - Starting a workout

/// What a new workout starts with: one entry per exercise, with its planned sets.
struct WorkoutPlan {
    struct Exercise {
        var templateId: String
        var restSeconds: Int?
        var notes: String?
        var supersetGroup: Int?
        var sets: [WorkoutSet]   // ids and parent ids are filled in on insert
    }
    var title: String
    var routineId: String?
    var exercises: [Exercise]
}

extension AppDatabase {
    func activeWorkout() throws -> WorkoutBundle? {
        try writer.read { db in
            guard let w = try Workout.filter(Column("is_in_progress") == true).fetchOne(db) else { return nil }
            return try Self.bundle(db, workout: w, withPrevious: true)
        }
    }

    func startEmptyWorkout(at start: Date = Date(), title: String = "") throws -> Workout {
        try begin(WorkoutPlan(title: title, routineId: nil, exercises: []), at: start)
    }

    /// Starts a workout from a routine: its exercises, rest times, notes and planned sets.
    /// Planned values become the set values; a rep range leaves reps empty (the hint shows last time).
    func startWorkout(fromRoutine routineId: String) throws -> Workout {
        let plan: WorkoutPlan = try writer.read { db in
            guard let routine = try Routine.fetchOne(db, key: routineId) else { throw WorkoutError.notFound }
            let items = try RoutineExercise.filter(Column("routine_id") == routineId).order(Column("position")).fetchAll(db)
            let sets = try RoutineSet.filter(items.map(\.id).contains(Column("routine_exercise_id")))
                .order(Column("position")).fetchAll(db)
            let byExercise = Dictionary(grouping: sets, by: \.routineExerciseId)
            return WorkoutPlan(title: routine.title, routineId: routine.id, exercises: items.map { item in
                WorkoutPlan.Exercise(
                    templateId: item.exerciseTemplateId, restSeconds: item.restSeconds, notes: item.notes,
                    supersetGroup: item.supersetGroup,
                    sets: (byExercise[item.id] ?? []).map { rs in
                        WorkoutSet(id: "", workoutExerciseId: "", position: rs.position, type: rs.type,
                                   weightKg: rs.weightKg, reps: rs.repRangeLow == nil ? rs.reps : nil,
                                   distanceM: rs.distanceM, durationS: rs.durationS)
                    })
            })
        }
        return try begin(plan)
    }

    /// "Copy workout": a new session with the same exercises and the values of the ticked sets, unticked.
    func startWorkout(copying workoutId: String) throws -> Workout {
        let plan: WorkoutPlan = try writer.read { db in
            guard let w = try Workout.fetchOne(db, key: workoutId) else { throw WorkoutError.notFound }
            let b = try Self.bundle(db, workout: w, withPrevious: false)
            return WorkoutPlan(title: w.title, routineId: w.routineId, exercises: b.exercises.map { e in
                WorkoutPlan.Exercise(
                    templateId: e.template.id, restSeconds: e.item.restSeconds, notes: e.item.notes,
                    supersetGroup: e.item.supersetGroup,
                    sets: e.sets.map { s in
                        var copy = s
                        copy.completed = false
                        copy.completedAt = nil
                        copy.rpe = nil
                        return copy
                    })
            })
        }
        return try begin(plan)
    }

    private func begin(_ plan: WorkoutPlan, at start: Date = Date()) throws -> Workout {
        do {
            return try writer.write { db in
                if try Workout.filter(Column("is_in_progress") == true).fetchCount(db) > 0 {
                    throw WorkoutError.alreadyRunning
                }
                let now = Date()
                let w = Workout(id: newID(), routineId: plan.routineId, title: plan.title, notes: nil, startTime: start,
                                endTime: nil, isInProgress: true, pausedSeconds: 0, restEndsAt: nil,
                                restExerciseId: nil, createdAt: now, updatedAt: now)
                try w.insert(db)
                let settings = try AppSettings.fetchOne(db, key: 1)
                for (i, planned) in plan.exercises.enumerated() {
                    guard let template = try ExerciseTemplate.fetchOne(db, key: planned.templateId) else { continue }
                    let item = WorkoutExercise(id: newID(), workoutId: w.id, exerciseTemplateId: planned.templateId,
                                               position: i, supersetGroup: planned.supersetGroup,
                                               restSeconds: planned.restSeconds ?? template.defaultRest(settings),
                                               notes: planned.notes)
                    try item.insert(db)
                    if planned.sets.isEmpty {
                        try Self.insertStartingSets(db, for: item, before: start)
                    } else {
                        for (j, var s) in planned.sets.enumerated() {
                            s.id = newID()
                            s.workoutExerciseId = item.id
                            s.position = j
                            try s.insert(db)
                        }
                    }
                }
                return w
            }
        } catch let error as DatabaseError where error.resultCode == .SQLITE_CONSTRAINT {
            // Two starts at the same instant: the partial unique index kept only one.
            throw WorkoutError.alreadyRunning
        }
    }
}

// MARK: - Editing a workout (in progress or finished)

extension AppDatabase {
    func addExercises(_ templateIds: [String], to workoutId: String) throws {
        try writer.write { db in
            guard let w = try Workout.fetchOne(db, key: workoutId) else { throw WorkoutError.notFound }
            let settings = try AppSettings.fetchOne(db, key: 1)
            var position = (try Int.fetchOne(db, sql: "SELECT MAX(position) FROM workout_exercise WHERE workout_id = ?",
                                              arguments: [workoutId]) ?? -1) + 1
            for templateId in templateIds {
                guard let template = try ExerciseTemplate.fetchOne(db, key: templateId) else { continue }
                let item = WorkoutExercise(id: newID(), workoutId: workoutId, exerciseTemplateId: templateId,
                                           position: position, supersetGroup: nil,
                                           restSeconds: template.defaultRest(settings),
                                           notes: nil)
                try item.insert(db)
                try Self.insertStartingSets(db, for: item, before: w.startTime)
                position += 1
            }
            try Self.touch(db, workoutId)
        }
    }

    func replaceExercise(_ exerciseId: String, with templateId: String) throws {
        try writer.write { db in
            guard var item = try WorkoutExercise.fetchOne(db, key: exerciseId),
                  let template = try ExerciseTemplate.fetchOne(db, key: templateId),
                  let w = try Workout.fetchOne(db, key: item.workoutId) else { return }
            let settings = try AppSettings.fetchOne(db, key: 1)
            try WorkoutSet.filter(Column("workout_exercise_id") == exerciseId).deleteAll(db)
            item.exerciseTemplateId = templateId
            item.restSeconds = template.defaultRest(settings)
            try item.update(db)
            try Self.insertStartingSets(db, for: item, before: w.startTime)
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

    /// Saves a workout (a running one, or a finished one after editing): drops unticked sets and
    /// empty exercises, closes it, recomputes records. `alsoRecompute` names exercises that were
    /// removed while editing. `bodyweightKg`, when given, is kept on the workout (its ranked scores
    /// use it) and becomes the weigh-in of that day. Returns how many records this workout holds.
    @discardableResult
    func finishWorkout(id: String, title: String, notes: String?, start: Date, end: Date,
                       bodyweightKg: Double? = nil, alsoRecompute: Set<String> = []) throws -> Int {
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
            if let bw = bodyweightKg, bw > 0 {
                w.bodyweightKg = bw
                try db.execute(sql: """
                    INSERT INTO body_measurement (date, weight_kg, created_at, updated_at) VALUES (?, ?, ?, ?)
                    ON CONFLICT(date) DO UPDATE SET weight_kg = excluded.weight_kg, updated_at = excluded.updated_at
                    """, arguments: [BodyMeasurement.key(for: start), bw, Date(), Date()])
            } else if w.bodyweightKg == nil {
                w.bodyweightKg = try Double.fetchOne(db, sql: "SELECT weight_kg FROM body_measurement WHERE weight_kg IS NOT NULL ORDER BY date DESC LIMIT 1")
            }
            try w.update(db)

            let templates = try String.fetchAll(db, sql: "SELECT DISTINCT exercise_template_id FROM workout_exercise WHERE workout_id = ?",
                                                arguments: [id])
            for templateId in Set(templates).union(alsoRecompute) {
                try Self.rebuildRecords(db, templateId: templateId)
            }
            return try PersonalRecord.filter(Column("workout_id") == id).fetchCount(db)
        }
    }

    func discardWorkout(id: String) throws {
        try writer.write { db in _ = try Workout.deleteOne(db, key: id) }
    }

    /// Puts a finished workout back exactly as it was (cancel on the edit screen).
    func restoreWorkout(_ snapshot: WorkoutBundle) throws {
        try writer.write { db in
            let before = try String.fetchAll(db, sql: "SELECT DISTINCT exercise_template_id FROM workout_exercise WHERE workout_id = ?",
                                             arguments: [snapshot.workout.id])
            try WorkoutExercise.filter(Column("workout_id") == snapshot.workout.id).deleteAll(db)
            try snapshot.workout.update(db)
            for e in snapshot.exercises {
                try e.item.insert(db)
                for s in e.sets { try s.insert(db) }
            }
            for templateId in Set(before).union(snapshot.templateIds) {
                try Self.rebuildRecords(db, templateId: templateId)
            }
        }
    }

    /// "Morning workout", "Evening workout"... used when the title is left empty.
    static func defaultTitle(for date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: return String(localized: "Morning workout")
        case 12..<17: return String(localized: "Afternoon workout")
        case 17..<22: return String(localized: "Evening workout")
        default: return String(localized: "Night workout")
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
                       AND s.weight_kg > 0 AND s.reps > 0) AS volume,
                  (SELECT COUNT(*) FROM personal_record p WHERE p.workout_id = w.id) AS record_count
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
                    volumeKg: row["volume"], setCount: row["set_count"], recordCount: row["record_count"],
                    exerciseNames: names[id] ?? [])
            }
        }
    }

    func workoutDetail(id: String, withPrevious: Bool = false) throws -> WorkoutBundle? {
        try writer.read { db in
            guard let w = try Workout.fetchOne(db, key: id) else { return nil }
            return try Self.bundle(db, workout: w, withPrevious: withPrevious)
        }
    }

    func deleteWorkout(id: String) throws {
        try writer.write { db in
            let templates = try String.fetchAll(db, sql: "SELECT DISTINCT exercise_template_id FROM workout_exercise WHERE workout_id = ?",
                                                arguments: [id])
            _ = try Workout.deleteOne(db, key: id)
            for templateId in templates { try Self.rebuildRecords(db, templateId: templateId) }
        }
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
        // "Last time in this routine" when that setting is on and the workout came from a routine.
        let previousSource = try AppSettings.fetchOne(db, key: 1)?.previousValuesSource
        let sameRoutine = withPrevious && workout.routineId != nil && previousSource == .sameRoutine
        var exercises: [WorkoutExerciseBundle] = []
        for item in items {
            guard let template = templateById[item.exerciseTemplateId] else { continue }
            var previous: [WorkoutSet] = []
            if withPrevious {
                if sameRoutine {
                    previous = try previousSets(db, templateId: template.id, before: workout.startTime,
                                                excludingWorkout: workout.id, routineId: workout.routineId)
                }
                if previous.isEmpty {
                    previous = try previousSets(db, templateId: template.id, before: workout.startTime, excludingWorkout: workout.id)
                }
            }
            exercises.append(WorkoutExerciseBundle(item: item, template: template,
                                                   sets: setsByExercise[item.id] ?? [], previous: previous))
        }
        return WorkoutBundle(workout: workout, exercises: exercises)
    }

    /// Completed sets of the most recent finished workout before `before` containing this exercise.
    static func previousSets(_ db: Database, templateId: String, before: Date, excludingWorkout: String,
                             routineId: String? = nil) throws -> [WorkoutSet] {
        try WorkoutSet.fetchAll(db, sql: """
            SELECT s.* FROM workout_set s
            WHERE s.completed = 1 AND s.workout_exercise_id = (
                SELECT e.id FROM workout_exercise e
                JOIN workout w ON w.id = e.workout_id
                WHERE e.exercise_template_id = ? AND w.is_in_progress = 0 AND w.id != ? AND w.start_time < ?
                  AND (? IS NULL OR w.routine_id = ?)
                ORDER BY w.start_time DESC, e.position ASC
                LIMIT 1)
            ORDER BY s.position
            """, arguments: [templateId, excludingWorkout, before, routineId, routineId])
    }

    /// New exercise in a workout: as many sets as last time, same set types, values empty
    /// (the PREVIOUS column shows last time's numbers). One normal set if never done.
    static func insertStartingSets(_ db: Database, for item: WorkoutExercise, before: Date) throws {
        let previous = try previousSets(db, templateId: item.exerciseTemplateId, before: before, excludingWorkout: item.workoutId)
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
