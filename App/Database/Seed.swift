import Foundation
import GRDB

/// Loads the bundled exercise library (Resources/exercises.json, written for this app).
enum Seed {
    struct Entry: Decodable {
        let id: String
        let title: String
        let type: ExerciseType
        let primary: Muscle
        let secondary: [Muscle]
        let equipment: Equipment
    }

    static func entries() throws -> [Entry] {
        let text = try AppDatabase.bundledText("exercises", ext: "json")
        return try JSONDecoder().decode([Entry].self, from: Data(text.utf8))
    }

    static func insertLibrary(_ db: Database) throws {
        let now = Date()
        for e in try entries() {
            let template = ExerciseTemplate(
                id: e.id, title: e.title, type: e.type, primaryMuscle: e.primary,
                equipment: e.equipment, isCustom: false, instructions: nil, pinnedNote: nil,
                restSeconds: nil, archivedAt: nil,
                searchKey: ExerciseTemplate.searchKey(for: e.title),
                createdAt: now, updatedAt: now)
            try template.insert(db, onConflict: .ignore)
            for m in e.secondary where m != e.primary {
                try ExerciseSecondaryMuscle(exerciseTemplateId: e.id, muscle: m).insert(db, onConflict: .ignore)
            }
        }
    }
}
