import Foundation
import GRDB

// Custom exercises (S05). Architecture: Library.createCustom / update / archiveOrDelete.

struct CustomExerciseDraft: Hashable {
    var id: String?
    var title = ""
    var type: ExerciseType = .weightReps
    var primaryMuscle: Muscle = .chest
    var secondary: Set<Muscle> = []
    var equipment: Equipment = .barbell

    var isValid: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

enum CustomExerciseError: LocalizedError {
    case duplicateName, invalid
    var errorDescription: String? {
        switch self {
        case .duplicateName: return String(localized: "You already have a custom exercise with this name.")
        case .invalid: return String(localized: "Give the exercise a name.")
        }
    }
}

extension AppDatabase {
    func customDraft(id: String) throws -> CustomExerciseDraft? {
        try writer.read { db in
            guard let t = try ExerciseTemplate.fetchOne(db, key: id), t.isCustom else { return nil }
            let secondary = try Muscle.fetchAll(db, sql: "SELECT muscle FROM exercise_secondary_muscle WHERE exercise_template_id = ?",
                                                arguments: [id])
            return CustomExerciseDraft(id: t.id, title: t.title, type: t.type, primaryMuscle: t.primaryMuscle,
                                       secondary: Set(secondary), equipment: t.equipment)
        }
    }

    /// Creates or updates a custom exercise. The type can only change while it has no history.
    @discardableResult
    func saveCustomExercise(_ draft: CustomExerciseDraft) throws -> ExerciseTemplate {
        guard draft.isValid else { throw CustomExerciseError.invalid }
        do {
            return try writer.write { db in
                let now = Date()
                let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                var t: ExerciseTemplate
                if let id = draft.id, var existing = try ExerciseTemplate.fetchOne(db, key: id) {
                    let used = try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM workout_exercise WHERE exercise_template_id = ?)",
                                                 arguments: [id]) ?? false
                    existing.title = title
                    if !used { existing.type = draft.type }
                    existing.primaryMuscle = draft.primaryMuscle
                    existing.equipment = draft.equipment
                    existing.searchKey = ExerciseTemplate.searchKey(for: title)
                    existing.updatedAt = now
                    try existing.update(db)
                    t = existing
                } else {
                    t = ExerciseTemplate(id: newID(), title: title, type: draft.type, primaryMuscle: draft.primaryMuscle,
                                         equipment: draft.equipment, isCustom: true, instructions: nil, pinnedNote: nil,
                                         restSeconds: nil, archivedAt: nil, searchKey: ExerciseTemplate.searchKey(for: title),
                                         createdAt: now, updatedAt: now)
                    try t.insert(db)
                }
                try ExerciseSecondaryMuscle.filter(Column("exercise_template_id") == t.id).deleteAll(db)
                for m in draft.secondary where m != draft.primaryMuscle {
                    try ExerciseSecondaryMuscle(exerciseTemplateId: t.id, muscle: m).insert(db)
                }
                return t
            }
        } catch let error as DatabaseError where error.resultCode == .SQLITE_CONSTRAINT {
            throw CustomExerciseError.duplicateName
        }
    }

    /// Deletes a custom exercise, or archives it when workouts or routines use it (history stays intact).
    func deleteCustomExercise(id: String) throws {
        try writer.write { db in
            guard let t = try ExerciseTemplate.fetchOne(db, key: id), t.isCustom else { return }
            let used = try Bool.fetchOne(db, sql: """
                SELECT EXISTS (SELECT 1 FROM workout_exercise WHERE exercise_template_id = ?)
                    OR EXISTS (SELECT 1 FROM routine_exercise WHERE exercise_template_id = ?)
                """, arguments: [id, id]) ?? true
            if used {
                try db.execute(sql: "UPDATE exercise_template SET archived_at = ?, updated_at = ? WHERE id = ?",
                               arguments: [Date(), Date(), id])
            } else {
                _ = try ExerciseTemplate.deleteOne(db, key: id)
            }
        }
    }

    func setPinnedNote(_ note: String?, forTemplate id: String) throws {
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        try writer.write { db in
            try db.execute(sql: "UPDATE exercise_template SET pinned_note = ?, updated_at = ? WHERE id = ?",
                           arguments: [(trimmed?.isEmpty ?? true) ? nil : trimmed, Date(), id])
        }
    }
}
