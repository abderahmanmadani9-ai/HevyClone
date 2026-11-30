import Foundation
import GRDB

// Routines and folders (S02, S03, S24). Architecture: Routines.*

/// A routine being edited, held in memory until Save.
struct RoutineDraft: Hashable {
    struct Exercise: Identifiable, Hashable {
        var id = newID()
        var template: ExerciseTemplate
        var restSeconds: Int?
        var notes: String = ""
        var supersetGroup: Int?
        var usesRepRange = false
        var sets: [Set]
    }

    struct Set: Identifiable, Hashable {
        var id = newID()
        var type: SetType = .normal
        var weightKg: Double?
        var reps: Int?
        var repLow: Int?
        var repHigh: Int?
        var distanceM: Double?
        var durationS: Int?
    }

    var id: String?
    var title: String = ""
    var folderId: String?
    var notes: String = ""
    var exercises: [Exercise] = []

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !exercises.isEmpty
    }
}

struct RoutineCard: Identifiable, Hashable {
    let routine: Routine
    let exerciseNames: [String]
    var lastDone: Date? = nil
    var id: String { routine.id }
}

struct FolderSection: Identifiable, Hashable {
    /// nil: routines outside any folder.
    let folder: RoutineFolder?
    let routines: [RoutineCard]
    var id: String { folder?.id ?? "no-folder" }
}

enum RoutineError: LocalizedError {
    case invalid
    var errorDescription: String? { String(localized: "Give the routine a name and at least one exercise.") }
}

extension AppDatabase {
    // MARK: Reading

    func routineSections() throws -> [FolderSection] {
        try writer.read { db in
            let folders = try RoutineFolder.order(Column("position"), Column("title")).fetchAll(db)
            let routines = try Routine.order(Column("position"), Column("title")).fetchAll(db)
            let items = try RoutineExercise.order(Column("position")).fetchAll(db)
            let titles = Dictionary(uniqueKeysWithValues: try ExerciseTemplate
                .fetchAll(db, keys: Swift.Set(items.map(\.exerciseTemplateId))).map { ($0.id, $0.title) })
            let names = Dictionary(grouping: items, by: \.routineId)
                .mapValues { $0.compactMap { titles[$0.exerciseTemplateId] } }
            var lastDone: [String: Date] = [:]
            for row in try Row.fetchAll(db, sql: """
                SELECT routine_id, MAX(start_time) AS last FROM workout
                WHERE is_in_progress = 0 AND routine_id IS NOT NULL GROUP BY routine_id
                """) {
                let id: String = row["routine_id"]
                let date: Date = row["last"]
                lastDone[id] = date
            }
            let cards = routines.map { RoutineCard(routine: $0, exerciseNames: names[$0.id] ?? [], lastDone: lastDone[$0.id]) }
            var sections = [FolderSection(folder: nil, routines: cards.filter { $0.routine.folderId == nil })]
            for f in folders {
                sections.append(FolderSection(folder: f, routines: cards.filter { $0.routine.folderId == f.id }))
            }
            return sections
        }
    }

    func folders() throws -> [RoutineFolder] {
        try writer.read { db in try RoutineFolder.order(Column("position"), Column("title")).fetchAll(db) }
    }

    func routineDraft(id: String) throws -> RoutineDraft? {
        try writer.read { db in
            guard let r = try Routine.fetchOne(db, key: id) else { return nil }
            let items = try RoutineExercise.filter(Column("routine_id") == id).order(Column("position")).fetchAll(db)
            let templates = Dictionary(uniqueKeysWithValues: try ExerciseTemplate
                .fetchAll(db, keys: Swift.Set(items.map(\.exerciseTemplateId))).map { ($0.id, $0) })
            let sets = try RoutineSet.filter(items.map(\.id).contains(Column("routine_exercise_id")))
                .order(Column("position")).fetchAll(db)
            let byExercise = Dictionary(grouping: sets, by: \.routineExerciseId)
            return RoutineDraft(id: r.id, title: r.title, folderId: r.folderId, notes: r.notes ?? "",
                                exercises: items.compactMap { item in
                guard let t = templates[item.exerciseTemplateId] else { return nil }
                let rs = byExercise[item.id] ?? []
                return RoutineDraft.Exercise(
                    template: t, restSeconds: item.restSeconds, notes: item.notes ?? "",
                    supersetGroup: item.supersetGroup, usesRepRange: rs.contains { $0.repRangeLow != nil },
                    sets: rs.map { s in
                        RoutineDraft.Set(type: s.type, weightKg: s.weightKg, reps: s.reps, repLow: s.repRangeLow,
                                         repHigh: s.repRangeHigh, distanceM: s.distanceM, durationS: s.durationS)
                    })
            })
        }
    }

    /// "Save as routine" from a finished workout: same exercises, the ticked sets as targets.
    func routineDraft(fromWorkout workoutId: String) throws -> RoutineDraft? {
        guard let b = try workoutDetail(id: workoutId) else { return nil }
        return RoutineDraft(id: nil, title: b.workout.title, folderId: nil, notes: "",
                            exercises: b.exercises.map { e in
            RoutineDraft.Exercise(template: e.template, restSeconds: e.item.restSeconds, notes: e.item.notes ?? "",
                                  supersetGroup: e.item.supersetGroup,
                                  sets: e.sets.map { s in
                RoutineDraft.Set(type: s.type, weightKg: s.weightKg, reps: s.reps, distanceM: s.distanceM, durationS: s.durationS)
            })
        })
    }

    // MARK: Writing

    /// Creates or replaces a routine with everything in the draft, in one transaction.
    @discardableResult
    func saveRoutine(_ draft: RoutineDraft) throws -> String {
        guard draft.isValid else { throw RoutineError.invalid }
        return try writer.write { db in
            let now = Date()
            let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            var routine: Routine
            if let id = draft.id, let existing = try Routine.fetchOne(db, key: id) {
                routine = existing
                routine.title = title
                routine.folderId = draft.folderId
                routine.notes = notes.isEmpty ? nil : notes
                routine.updatedAt = now
                try routine.update(db)
                try RoutineExercise.filter(Column("routine_id") == id).deleteAll(db)
            } else {
                let position = (try Int.fetchOne(db, sql: "SELECT MAX(position) FROM routine") ?? -1) + 1
                routine = Routine(id: draft.id ?? newID(), folderId: draft.folderId, title: title,
                                  notes: notes.isEmpty ? nil : notes, position: position, createdAt: now, updatedAt: now)
                try routine.insert(db)
            }
            for (i, e) in draft.exercises.enumerated() {
                let note = e.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                let item = RoutineExercise(id: newID(), routineId: routine.id, exerciseTemplateId: e.template.id,
                                           position: i, supersetGroup: e.supersetGroup, restSeconds: e.restSeconds,
                                           notes: note.isEmpty ? nil : note)
                try item.insert(db)
                for (j, s) in e.sets.enumerated() {
                    let low = e.usesRepRange ? s.repLow : nil
                    var high = e.usesRepRange ? s.repHigh : nil
                    if let l = low, let h = high, h < l { high = l }
                    try RoutineSet(id: newID(), routineExerciseId: item.id, position: j, type: s.type,
                                   weightKg: s.weightKg, reps: e.usesRepRange ? nil : s.reps,
                                   repRangeLow: low, repRangeHigh: low == nil ? nil : high,
                                   distanceM: s.distanceM, durationS: s.durationS).insert(db)
                }
            }
            return routine.id
        }
    }

    func duplicateRoutine(id: String) throws {
        guard var draft = try routineDraft(id: id) else { return }
        draft.id = nil
        draft.title += " (copy)"
        try saveRoutine(draft)
    }

    func deleteRoutine(id: String) throws {
        try writer.write { db in _ = try Routine.deleteOne(db, key: id) }
    }

    func moveRoutine(id: String, toFolder folderId: String?) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE routine SET folder_id = ?, updated_at = ? WHERE id = ?",
                           arguments: [folderId, Date(), id])
        }
    }

    @discardableResult
    func createFolder(title: String) throws -> RoutineFolder {
        try writer.write { db in
            let now = Date()
            let position = (try Int.fetchOne(db, sql: "SELECT MAX(position) FROM routine_folder") ?? -1) + 1
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let folder = RoutineFolder(id: newID(), title: name.isEmpty ? "New folder" : name,
                                       position: position, createdAt: now, updatedAt: now)
            try folder.insert(db)
            return folder
        }
    }

    func renameFolder(id: String, title: String) throws {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        try writer.write { db in
            try db.execute(sql: "UPDATE routine_folder SET title = ?, updated_at = ? WHERE id = ?", arguments: [name, Date(), id])
        }
    }

    /// Deletes the folder; its routines move out of it, they are not deleted.
    func deleteFolder(id: String) throws {
        try writer.write { db in _ = try RoutineFolder.deleteOne(db, key: id) }
    }

    // MARK: Routine vs. today's workout

    /// True when the workout's exercises or set structure differ from its routine.
    func workoutDiffersFromRoutine(_ bundle: WorkoutBundle) throws -> Bool {
        guard let rid = bundle.workout.routineId, let draft = try routineDraft(id: rid) else { return false }
        let done = bundle.exercises.compactMap { e -> (String, [SetType])? in
            let ticked = e.sets.filter(\.completed)
            return ticked.isEmpty ? nil : (e.template.id, ticked.map(\.type))
        }
        let planned = draft.exercises.map { ($0.template.id, $0.sets.map(\.type)) }
        return done.map(\.0) != planned.map(\.0) || done.map(\.1) != planned.map(\.1)
    }

    /// Rewrites the routine from a finished workout: its exercises, ticked sets and values.
    /// Exercises that used a rep range keep their range.
    func updateRoutine(fromWorkout workoutId: String) throws {
        guard let b = try workoutDetail(id: workoutId), let rid = b.workout.routineId,
              var draft = try routineDraft(id: rid) else { return }
        let old = Dictionary(draft.exercises.map { ($0.template.id, $0) }, uniquingKeysWith: { a, _ in a })
        draft.exercises = b.exercises.map { e in
            let before = old[e.template.id]
            let range = before?.usesRepRange == true ? before?.sets.last : nil
            return RoutineDraft.Exercise(
                template: e.template, restSeconds: e.item.restSeconds, notes: e.item.notes ?? before?.notes ?? "",
                supersetGroup: e.item.supersetGroup, usesRepRange: range != nil,
                sets: e.sets.map { s in
                    RoutineDraft.Set(type: s.type, weightKg: s.weightKg, reps: s.reps,
                                     repLow: range?.repLow, repHigh: range?.repHigh,
                                     distanceM: s.distanceM, durationS: s.durationS)
                })
        }
        try saveRoutine(draft)
    }
}
