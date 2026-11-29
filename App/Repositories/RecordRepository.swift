import Foundation
import GRDB

// Personal records and per-exercise progress (S19). Architecture: Stats.exerciseSummary / exerciseHistory.

/// One finished workout's sets of one exercise.
struct ExerciseSession: Identifiable, Hashable {
    let workoutId: String
    let title: String
    let date: Date
    /// Completed sets, warm-ups included, in order.
    let sets: [WorkoutSet]
    var id: String { workoutId }
}

struct ExerciseStats {
    let template: ExerciseTemplate
    let secondary: [Muscle]
    /// Oldest first.
    let sessions: [ExerciseSession]
    let bests: [RecordKey: RecordBest]
    let events: [RecordEngine.Event]
}

extension AppDatabase {
    /// Finished sessions of an exercise, oldest first.
    static func sessions(_ db: Database, templateId: String, excludingWorkout: String? = nil) throws -> [ExerciseSession] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT s.*, w.id AS w_id, w.title AS w_title, w.start_time AS w_start
            FROM workout_set s
            JOIN workout_exercise e ON e.id = s.workout_exercise_id
            JOIN workout w ON w.id = e.workout_id
            WHERE e.exercise_template_id = ? AND w.is_in_progress = 0 AND s.completed = 1 AND w.id != ?
            ORDER BY w.start_time, e.position, s.position
            """, arguments: [templateId, excludingWorkout ?? ""])
        var order: [String] = []
        var meta: [String: (title: String, date: Date)] = [:]
        var sets: [String: [WorkoutSet]] = [:]
        for row in rows {
            let wid: String = row["w_id"]
            if meta[wid] == nil {
                order.append(wid)
                let title: String = row["w_title"]
                let date: Date = row["w_start"]
                meta[wid] = (title, date)
            }
            sets[wid, default: []].append(try WorkoutSet(row: row))
        }
        return order.map { wid in
            ExerciseSession(workoutId: wid, title: meta[wid]!.title, date: meta[wid]!.date, sets: sets[wid] ?? [])
        }
    }

    /// Recomputes the stored record events of one exercise from its whole history.
    static func rebuildRecords(_ db: Database, templateId: String) throws {
        try PersonalRecord.filter(Column("exercise_template_id") == templateId).deleteAll(db)
        guard let template = try ExerciseTemplate.fetchOne(db, key: templateId) else { return }
        let sessions = try Self.sessions(db, templateId: templateId)
            .map { RecordEngine.Session(workoutId: $0.workoutId, date: $0.date, sets: $0.sets) }
        for e in RecordEngine.run(sessions, type: template.type).events {
            try PersonalRecord(id: newID(), exerciseTemplateId: templateId, kind: e.key.kind, reps: e.key.reps,
                               value: e.value, workoutId: e.workoutId, workoutSetId: e.setId, achievedAt: e.date)
                .insert(db)
        }
    }

    /// Bests from finished workouts only (what a live set has to beat).
    func historyBests(templateId: String, type: ExerciseType, excludingWorkout: String?) throws -> [RecordKey: RecordBest] {
        try writer.read { db in
            let sessions = try Self.sessions(db, templateId: templateId, excludingWorkout: excludingWorkout)
                .map { RecordEngine.Session(workoutId: $0.workoutId, date: $0.date, sets: $0.sets) }
            return RecordEngine.run(sessions, type: type).bests
        }
    }

    func exerciseStats(templateId: String) throws -> ExerciseStats? {
        try writer.read { db in
            guard let template = try ExerciseTemplate.fetchOne(db, key: templateId) else { return nil }
            let secondary = try Muscle.fetchAll(db, sql: "SELECT muscle FROM exercise_secondary_muscle WHERE exercise_template_id = ?",
                                                arguments: [templateId])
            let sessions = try Self.sessions(db, templateId: templateId)
            let result = RecordEngine.run(sessions.map { RecordEngine.Session(workoutId: $0.workoutId, date: $0.date, sets: $0.sets) },
                                          type: template.type)
            return ExerciseStats(template: template, secondary: secondary, sessions: sessions,
                                 bests: result.bests, events: result.events)
        }
    }

    /// Records set in one workout (for badges on the detail screen).
    func records(forWorkout workoutId: String) throws -> [PersonalRecord] {
        try writer.read { db in
            try PersonalRecord.filter(Column("workout_id") == workoutId).fetchAll(db)
        }
    }
}
