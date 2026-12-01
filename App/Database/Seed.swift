import Foundation
import GRDB

/// The bundled exercise library: the 40 ranked exercises of Resources/ranked_exercises_male.json,
/// with search words and the old ids they replace in Resources/ranked_exercise_aliases.json.
enum Seed {
    static let aliasesResource = "ranked_exercise_aliases"

    struct Aliases: Decodable {
        /// Old built-in id → catalogue id. History of the old id moves to the new one.
        let legacyIds: [String: String]
        /// Catalogue id → extra search words (French names, old titles).
        let aliases: [String: [String]]
    }

    static func aliases() throws -> Aliases {
        let text = try AppDatabase.bundledText(aliasesResource, ext: "json")
        return try JSONDecoder().decode(Aliases.self, from: Data(text.utf8))
    }

    static func catalog() throws -> StrengthCatalog {
        try StrengthCatalog.decode(StrengthCatalog.bundledText())
    }

    /// Text both bundled files are hashed from, to re-sync after an app update changes either.
    static func bundledFingerprintText() throws -> String {
        try StrengthCatalog.bundledText() + "\n" + AppDatabase.bundledText(aliasesResource, ext: "json")
    }

    private static func searchKey(_ entry: StrengthCatalog.Entry, _ aliases: Aliases) -> String {
        ExerciseTemplate.searchKey(for: ([entry.name] + (aliases.aliases[entry.id] ?? [])).joined(separator: " "))
    }

    /// First-version seed (migration `seed-library-v1`): only the columns schema v1 has.
    /// Later migrations add the ranked columns and `sync` fills them.
    static func insertBasic(_ db: Database) throws {
        let catalog = try catalog()
        let aliases = try aliases()
        for e in catalog.exercises {
            try db.execute(sql: """
                INSERT OR IGNORE INTO exercise_template (id, title, type, primary_muscle, equipment, is_custom, search_key)
                VALUES (?, ?, ?, ?, ?, 0, ?)
                """, arguments: [e.id, e.name, e.exerciseType, e.legacyPrimary, e.equipment.stored, searchKey(e, aliases)])
            for m in e.legacySecondary {
                try db.execute(sql: "INSERT OR IGNORE INTO exercise_secondary_muscle (exercise_template_id, muscle) VALUES (?, ?)",
                               arguments: [e.id, m])
            }
        }
    }

    /// Brings the built-in exercises on the phone in line with the bundled catalogue:
    /// inserts missing ones; resets names, type, muscles, equipment, search words and ranking data;
    /// and retires every other built-in exercise: it becomes a custom, unranked exercise if your
    /// history or a routine uses it, and is deleted otherwise. Your notes, photos and rest times stay.
    /// Custom exercises are never touched. Safe to run any number of times.
    static func sync(_ db: Database) throws {
        let now = Date()
        let catalog = try catalog()
        let aliases = try aliases()
        let shipped = Set(catalog.exercises.map(\.id))

        for e in catalog.exercises {
            let key = searchKey(e, aliases)
            if var existing = try ExerciseTemplate.fetchOne(db, key: e.id) {
                guard !existing.isCustom else { continue }
                existing.title = e.name
                existing.type = e.exerciseType
                existing.primaryMuscle = e.legacyPrimary
                existing.equipment = e.equipment.stored
                existing.searchKey = key
                existing.archivedAt = nil
                existing.weightInputMode = e.weightInputMode
                existing.bwMultiplier = e.bwMultiplier
                existing.isRanked = e.isRanked
                existing.updatedAt = now
                try existing.update(db)
            } else {
                let template = ExerciseTemplate(
                    id: e.id, title: e.name, type: e.exerciseType, primaryMuscle: e.legacyPrimary,
                    equipment: e.equipment.stored, isCustom: false, instructions: nil, pinnedNote: nil,
                    restSeconds: nil, archivedAt: nil, searchKey: key, createdAt: now, updatedAt: now,
                    weightInputMode: e.weightInputMode, bwMultiplier: e.bwMultiplier, isRanked: e.isRanked)
                try template.insert(db)
            }
            try ExerciseSecondaryMuscle.filter(Column("exercise_template_id") == e.id).deleteAll(db)
            for m in e.legacySecondary {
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
                try convertToCustom(db, id: id, now: now)
            } else {
                _ = try ExerciseTemplate.deleteOne(db, key: id)
            }
        }
    }

    /// A retired built-in exercise that history uses becomes yours: custom, unranked, visible again.
    private static func convertToCustom(_ db: Database, id: String, now: Date) throws {
        guard let title = try String.fetchOne(db, sql: "SELECT title FROM exercise_template WHERE id = ?", arguments: [id]) else { return }
        // Custom titles are unique (among visible ones): add " (2)", " (3)"… on a clash.
        var candidate = title
        var n = 2
        while try Bool.fetchOne(db, sql: """
            SELECT EXISTS (SELECT 1 FROM exercise_template
                           WHERE is_custom = 1 AND archived_at IS NULL AND lower(title) = lower(?) AND id != ?)
            """, arguments: [candidate, id]) ?? false {
            candidate = "\(title) (\(n))"
            n += 1
        }
        try db.execute(sql: """
            UPDATE exercise_template
            SET is_custom = 1, is_ranked = 0, weight_input_mode = 'total', bw_multiplier = 0,
                archived_at = NULL, title = ?, search_key = ?, updated_at = ?
            WHERE id = ?
            """, arguments: [candidate, ExerciseTemplate.searchKey(for: candidate), now, id])
    }

    /// Moves the history, routines and per-exercise settings of old built-in ids onto the catalogue id
    /// that replaces them (e.g. `deadlift` → `barbell_deadlift`, `weighted_pull_up` → `pull_up`),
    /// then deletes the old ids. Returns the catalogue ids that received history (their records
    /// need rebuilding). Custom exercises are never merged.
    @discardableResult
    static func mergeLegacyIds(_ db: Database) throws -> Set<String> {
        let catalog = try catalog()
        let aliases = try aliases()
        let now = Date()
        var touched: Set<String> = []
        for (oldId, newId) in aliases.legacyIds.sorted(by: { $0.key < $1.key }) {
            guard let entry = catalog.entry(newId),
                  let old = try ExerciseTemplate.fetchOne(db, key: oldId), !old.isCustom else { continue }
            if try ExerciseTemplate.fetchOne(db, key: newId) == nil {
                // Bare row; `sync` fills in the ranking columns right after.
                try db.execute(sql: """
                    INSERT INTO exercise_template (id, title, type, primary_muscle, equipment, is_custom, search_key)
                    VALUES (?, ?, ?, ?, ?, 0, ?)
                    """, arguments: [newId, entry.name, entry.exerciseType, entry.legacyPrimary, entry.equipment.stored,
                                     searchKey(entry, aliases)])
            }
            // Keep what you set on the old exercise when the new one has nothing yet.
            try db.execute(sql: """
                UPDATE exercise_template SET
                  pinned_note = COALESCE(pinned_note, ?),
                  rest_seconds = COALESCE(rest_seconds, ?),
                  image_path = COALESCE(image_path, ?),
                  weight_unit_override = COALESCE(weight_unit_override,
                      (SELECT weight_unit_override FROM exercise_template WHERE id = ?)),
                  updated_at = ?
                WHERE id = ?
                """, arguments: [old.pinnedNote, old.restSeconds, old.imagePath, oldId, now, newId])
            let used = try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM workout_exercise WHERE exercise_template_id = ?)",
                                         arguments: [oldId]) ?? false
            if used { touched.insert(newId) }
            try db.execute(sql: "UPDATE workout_exercise SET exercise_template_id = ? WHERE exercise_template_id = ?",
                           arguments: [newId, oldId])
            try db.execute(sql: "UPDATE routine_exercise SET exercise_template_id = ? WHERE exercise_template_id = ?",
                           arguments: [newId, oldId])
            // Records and secondary muscles of the old id go with it (on delete cascade).
            _ = try ExerciseTemplate.deleteOne(db, key: oldId)
        }
        return touched
    }

    /// Profile › Settings › Reset library: the 40 catalogue exercises as shipped (missing ones put
    /// back, names and muscles restored), other built-in leftovers retired. History, custom exercises,
    /// notes and photos are kept. Records are rebuilt for the catalogue exercises.
    static func resetLibrary(_ db: Database) throws {
        try mergeLegacyIds(db)
        try sync(db)
        for e in try catalog().exercises {
            try AppDatabase.rebuildRecords(db, templateId: e.id)
        }
    }
}
