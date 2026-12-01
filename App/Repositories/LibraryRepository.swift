import Foundation
import GRDB

// Exercise library (S04, S05). Architecture: Library.*

extension AppDatabase {
    func exercises(matching text: String = "", muscle: Muscle? = nil, equipment: Equipment? = nil) throws -> [ExerciseTemplate] {
        try writer.read { db in
            var request = ExerciseTemplate.filter(Column("archived_at") == nil)
            let key = ExerciseTemplate.searchKey(for: text.trimmingCharacters(in: .whitespaces))
            if !key.isEmpty {
                // Every word must appear somewhere in the title, in any order.
                for word in key.split(separator: " ") {
                    let escaped = word.replacingOccurrences(of: "%", with: "").replacingOccurrences(of: "_", with: "")
                    if escaped.isEmpty { continue }
                    request = request.filter(Column("search_key").like("%\(escaped)%"))
                }
            }
            if let muscle {
                request = request.filter(
                    sql: "primary_muscle = ? OR id IN (SELECT exercise_template_id FROM exercise_secondary_muscle WHERE muscle = ?)",
                    arguments: [muscle.rawValue, muscle.rawValue])
            }
            if let equipment {
                request = request.filter(Column("equipment") == equipment)
            }
            return try request.order(Column("search_key")).fetchAll(db)
        }
    }

    /// Exercises used in the most recent finished workouts, newest first.
    func recentExerciseIds(limit: Int = 8) throws -> [String] {
        try writer.read { db in
            try String.fetchAll(db, sql: """
                SELECT we.exercise_template_id
                FROM workout_exercise we
                JOIN workout w ON w.id = we.workout_id
                WHERE w.is_in_progress = 0
                GROUP BY we.exercise_template_id
                ORDER BY MAX(w.start_time) DESC
                LIMIT ?
                """, arguments: [limit])
        }
    }

    func exercise(id: String) throws -> ExerciseTemplate? {
        try writer.read { db in try ExerciseTemplate.fetchOne(db, key: id) }
    }

    func exerciseCount() throws -> Int {
        try writer.read { db in try ExerciseTemplate.fetchCount(db) }
    }

    /// Puts the 40 ranked exercises back as shipped. History, custom exercises, notes and photos stay.
    func resetExerciseLibrary() throws {
        try writer.write { db in try Seed.resetLibrary(db) }
    }
}
