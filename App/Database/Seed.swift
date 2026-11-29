import Foundation
import GRDB

/// The bundled exercise library (Resources/exercises.json, written for this app).
enum Seed {
    struct Entry: Decodable {
        let id: String
        let title: String
        let type: ExerciseType
        let primary: Muscle
        let secondary: [Muscle]
        let equipment: Equipment
        let aliases: [String]?
    }

    static func entries() throws -> [Entry] {
        let text = try AppDatabase.bundledText("exercises", ext: "json")
        return try JSONDecoder().decode([Entry].self, from: Data(text.utf8))
    }

    /// Brings the built-in exercises on the phone in line with the bundled file:
    /// inserts new ones, updates names, muscles and search words of existing ones,
    /// and retires the ones no longer shipped: archived if your history uses them, deleted if not.
    /// Custom exercises are never touched. Safe to run any number of times.
    static func sync(_ db: Database) throws {
        let now = Date()
        let entries = try entries()
        let shipped = Set(entries.map(\.id))

        for e in entries {
            let key = ExerciseTemplate.searchKey(for: ([e.title] + (e.aliases ?? [])).joined(separator: " "))
            if var existing = try ExerciseTemplate.fetchOne(db, key: e.id) {
                guard !existing.isCustom else { continue }
                existing.title = e.title
                existing.type = e.type
                existing.primaryMuscle = e.primary
                existing.equipment = e.equipment
                existing.searchKey = key
                existing.archivedAt = nil
                existing.updatedAt = now
                try existing.update(db)
            } else {
                let template = ExerciseTemplate(
                    id: e.id, title: e.title, type: e.type, primaryMuscle: e.primary,
                    equipment: e.equipment, isCustom: false, instructions: nil, pinnedNote: nil,
                    restSeconds: nil, archivedAt: nil, searchKey: key, createdAt: now, updatedAt: now)
                try template.insert(db)
            }
            try ExerciseSecondaryMuscle.filter(Column("exercise_template_id") == e.id).deleteAll(db)
            for m in Set(e.secondary) where m != e.primary {
                try ExerciseSecondaryMuscle(exerciseTemplateId: e.id, muscle: m).insert(db)
            }
        }

        let retired = try String.fetchAll(db, sql: "SELECT id FROM exercise_template WHERE is_custom = 0")
            .filter { !shipped.contains($0) }
        for id in retired {
            let used = try Bool.fetchOne(db, sql: """
                SELECT EXISTS (SELECT 1 FROM workout_exercise WHERE exercise_template_id = ?)
                    OR EXISTS (SELECT 1 FROM routine_exercise WHERE exercise_template_id = ?)
                """, arguments: [id, id]) ?? true
            if used {
                try db.execute(sql: "UPDATE exercise_template SET archived_at = ?, updated_at = ? WHERE id = ? AND archived_at IS NULL",
                               arguments: [now, now, id])
            } else {
                _ = try ExerciseTemplate.deleteOne(db, key: id)
            }
        }
    }
}
