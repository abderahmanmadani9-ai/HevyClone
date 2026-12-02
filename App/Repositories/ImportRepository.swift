import Foundation
import GRDB

// CSV import (F14 in reverse): Forge's own export, and best effort for Hevy's CSV export.
// Never deletes anything: workouts already present (same start time) are skipped.

struct ImportSummary: Equatable {
    var workoutsImported = 0
    var workoutsSkipped = 0
    var setsImported = 0
    var exercisesCreated = 0
    /// Routines made from workout names that come back at least twice in the file.
    var routinesCreated = 0
}

enum ImportError: LocalizedError {
    case unreadable, unknownFormat, empty
    var errorDescription: String? {
        switch self {
        case .unreadable: return String(localized: "The file couldn't be read.")
        case .unknownFormat: return String(localized: "This CSV isn't a workout export Forge knows.")
        case .empty: return String(localized: "The file has no sets in it.")
        }
    }
}

enum CSVParser {
    /// RFC 4180-style: commas, quotes doubled inside quoted fields, newlines allowed in quotes.
    static func rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n"))
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 } else { inQuotes = false }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",": row.append(field); field = ""
                case "\n":
                    row.append(field); field = ""
                    if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                    row = []
                default: field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}

extension AppDatabase {
    /// One imported set before it is written.
    private struct ImportedSet {
        var workoutTitle: String
        var start: Date
        var end: Date?
        var workoutNotes: String?
        var exercise: String
        var exerciseNotes: String?
        var type: SetType
        var weightKg: Double?
        var reps: Int?
        var distanceM: Double?
        var durationS: Int?
        var rpe: Double?
    }

    func importCSV(_ text: String) throws -> ImportSummary {
        let table = CSVParser.rows(text)
        guard let header = table.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) else { throw ImportError.empty }
        let sets = try Self.parse(header: header, rows: Array(table.dropFirst()))
        guard !sets.isEmpty else { throw ImportError.empty }

        let (written, imported) = try writer.write { db -> (ImportSummary, [(id: String, title: String, start: Date)]) in
            var summary = ImportSummary()
            var imported: [(id: String, title: String, start: Date)] = []
            var touched = Set<String>()
            // Group into workouts by start time + title, keeping file order.
            var order: [String] = []
            var groups: [String: [ImportedSet]] = [:]
            for s in sets {
                let key = "\(Int(s.start.timeIntervalSince1970))|\(s.workoutTitle)"
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(s)
            }
            let templates = try ExerciseTemplate.fetchAll(db)
            var byTitle = Dictionary(templates.map { ($0.title.lowercased(), $0) }, uniquingKeysWith: { a, b in a.isCustom ? b : a })
            // Old names of the ranked exercises ("Squat (Barbell)", "Pull-Up (Weighted)", French names).
            let byId = Dictionary(templates.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            var byAlias: [String: ExerciseTemplate] = [:]
            for (id, aliases) in (try? Seed.aliases().aliases) ?? [:] {
                guard let t = byId[id], t.archivedAt == nil else { continue }
                for alias in aliases where byAlias[alias.lowercased()] == nil { byAlias[alias.lowercased()] = t }
            }

            for key in order {
                guard let rows = groups[key], let first = rows.first else { continue }
                let exists = try Int.fetchOne(db, sql: """
                    SELECT COUNT(*) FROM workout WHERE is_in_progress = 0 AND ABS(julianday(start_time) - julianday(?)) * 86400 < 61
                    """, arguments: [first.start]) ?? 0
                if exists > 0 { summary.workoutsSkipped += 1; continue }

                let now = Date()
                let end = rows.compactMap(\.end).max() ?? first.start.addingTimeInterval(3600)
                let w = Workout(id: newID(), routineId: nil,
                                title: first.workoutTitle.isEmpty ? Self.defaultTitle(for: first.start) : first.workoutTitle,
                                notes: first.workoutNotes?.isEmpty == false ? first.workoutNotes : nil,
                                startTime: first.start, endTime: max(end, first.start), isInProgress: false,
                                pausedSeconds: 0, restEndsAt: nil, restExerciseId: nil, createdAt: now, updatedAt: now)
                try w.insert(db)
                if !first.workoutTitle.isEmpty { imported.append((w.id, first.workoutTitle, first.start)) }

                var exerciseOrder: [String] = []
                var byExercise: [String: [ImportedSet]] = [:]
                for r in rows {
                    if byExercise[r.exercise] == nil { exerciseOrder.append(r.exercise) }
                    byExercise[r.exercise, default: []].append(r)
                }
                for (position, name) in exerciseOrder.enumerated() {
                    let exerciseSets = byExercise[name] ?? []
                    let template: ExerciseTemplate
                    if let t = byTitle[name.lowercased()] ?? byAlias[name.lowercased()] ?? Self.fuzzyTemplate(name, in: templates) {
                        template = t
                    } else {
                        template = try Self.createImportedExercise(db, title: name, sample: exerciseSets)
                        byTitle[name.lowercased()] = template
                        summary.exercisesCreated += 1
                    }
                    let item = WorkoutExercise(id: newID(), workoutId: w.id, exerciseTemplateId: template.id, position: position,
                                               supersetGroup: nil, restSeconds: template.restSeconds,
                                               notes: exerciseSets.first?.exerciseNotes?.isEmpty == false ? exerciseSets.first?.exerciseNotes : nil)
                    try item.insert(db)
                    for (i, s) in exerciseSets.enumerated() {
                        try WorkoutSet(id: newID(), workoutExerciseId: item.id, position: i, type: s.type,
                                       weightKg: s.weightKg, reps: s.reps, distanceM: s.distanceM, durationS: s.durationS,
                                       rpe: s.rpe.flatMap { (6...10).contains($0) ? ($0 * 2).rounded() / 2 : nil },
                                       completed: true, completedAt: first.start).insert(db)
                        summary.setsImported += 1
                    }
                    touched.insert(template.id)
                }
                summary.workoutsImported += 1
            }
            for id in touched { try Self.rebuildRecords(db, templateId: id) }
            return (summary, imported)
        }
        var summary = written
        summary.routinesCreated = try routinesFromWorkouts(imported)
        return summary
    }

    /// "Create routines from my history": the same rule as on import, over every finished workout.
    @discardableResult
    func createRoutinesFromHistory() throws -> Int {
        let workouts = try writer.read { db in
            try Row.fetchAll(db, sql: "SELECT id, title, start_time FROM workout WHERE is_in_progress = 0").map { row in
                (id: row["id"] as String, title: row["title"] as String, start: row["start_time"] as Date)
            }
        }
        return try routinesFromWorkouts(workouts)
    }

    /// Hevy and Strong exports have no routines, only workout names. A name that comes back at least
    /// twice is treated as a routine: it is created from the latest of those workouts (same exercises
    /// and sets), unless a routine with that name exists already, and the workouts are linked to it.
    /// Generic names ("Morning workout"…) are skipped. Returns how many routines were created.
    func routinesFromWorkouts(_ imported: [(id: String, title: String, start: Date)]) throws -> Int {
        let generic: Set<String> = Set(["morning workout", "afternoon workout", "evening workout", "night workout",
                                        "workout", "séance", "entraînement"]
            + [5, 13, 18, 23].map { hour -> String in
                let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
                return Self.defaultTitle(for: date).lowercased()
            })
        let groups = Dictionary(grouping: imported) { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var created = 0
        for (key, workouts) in groups.sorted(by: { $0.key < $1.key }) where workouts.count >= 2 && !generic.contains(key) {
            guard let latest = workouts.max(by: { $0.start < $1.start }) else { continue }
            let existing = try writer.read { db in
                try String.fetchOne(db, sql: "SELECT id FROM routine WHERE lower(trim(title)) = ?", arguments: [key])
            }
            var routineId = existing
            if routineId == nil, var draft = try routineDraft(fromWorkout: latest.id), draft.isValid {
                draft.title = latest.title.trimmingCharacters(in: .whitespacesAndNewlines)
                routineId = try saveRoutine(draft)
                created += 1
            }
            guard let routineId else { continue }
            try writer.write { db in
                for w in workouts {
                    try db.execute(sql: "UPDATE workout SET routine_id = ? WHERE id = ? AND routine_id IS NULL",
                                   arguments: [routineId, w.id])
                }
            }
        }
        return created
    }

    // MARK: Parsing

    private static func parse(header: [String], rows: [[String]]) throws -> [ImportedSet] {
        func col(_ names: String...) -> Int? { names.compactMap { header.firstIndex(of: $0) }.first }
        func value(_ row: [String], _ i: Int?) -> String? {
            guard let i, i < row.count else { return nil }
            let v = row[i].trimmingCharacters(in: .whitespaces)
            return v.isEmpty ? nil : v
        }

        // Forge: workout,start,end,exercise,set,set_type,weight_kg|weight_lb,reps,distance_m,duration_s,rpe,...
        // Hevy: title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,
        //       weight_kg|weight_lbs,reps,distance_km|distance_miles,duration_seconds,rpe
        // Strong: date,workout name,duration,exercise name,set order (W/D/F or a number),weight,reps,
        //         distance (km),seconds,notes,workout notes,rpe
        guard let titleCol = col("workout", "title", "workout name"), let startCol = col("start", "start_time", "date"),
              let exerciseCol = col("exercise", "exercise_title", "exercise name") else { throw ImportError.unknownFormat }
        let endCol = col("end", "end_time")
        let notesCol = col("workout_notes", "description", "workout notes")
        let exNotesCol = col("exercise_notes", "notes")
        let typeCol = col("set_type")
        let orderCol = col("set order")
        let kgCol = col("weight_kg", "weight (kg)", "weight"), lbCol = col("weight_lb", "weight_lbs", "weight (lbs)")
        let repsCol = col("reps")
        let mCol = col("distance_m"), kmCol = col("distance_km", "distance"), miCol = col("distance_miles")
        let durCol = col("duration_s", "duration_seconds", "seconds")
        let rpeCol = col("rpe")

        var out: [ImportedSet] = []
        for row in rows {
            guard let exercise = value(row, exerciseCol), let startText = value(row, startCol),
                  let start = parseDate(startText) else { continue }
            var weight: Double?
            if let v = value(row, kgCol).flatMap(Format.parseNumber) { weight = v }
            else if let v = value(row, lbCol).flatMap(Format.parseNumber) { weight = WeightUnit.lbs.toKg(v) }
            var distance: Double?
            if let v = value(row, mCol).flatMap(Format.parseNumber) { distance = v }
            else if let v = value(row, kmCol).flatMap(Format.parseNumber) { distance = v * 1000 }
            else if let v = value(row, miCol).flatMap(Format.parseNumber) { distance = v * DistanceUnit.metresPerMile }
            var typeText = value(row, typeCol)?.lowercased() ?? "normal"
            if typeCol == nil, let order = value(row, orderCol)?.uppercased() {
                typeText = order == "W" ? "warmup" : order == "D" ? "dropset" : order == "F" ? "failure" : "normal"
            }
            let type: SetType = typeText.contains("warm") ? .warmup : typeText.contains("drop") ? .dropset
                : typeText.contains("fail") ? .failure : .normal
            out.append(ImportedSet(
                workoutTitle: value(row, titleCol) ?? "", start: start, end: value(row, endCol).flatMap(parseDate),
                workoutNotes: value(row, notesCol), exercise: exercise, exerciseNotes: value(row, exNotesCol),
                type: type, weightKg: weight, reps: value(row, repsCol).flatMap { Format.parseNumber($0) }.map { Int($0.rounded()) },
                distanceM: distance, durationS: value(row, durCol).flatMap { Format.parseNumber($0) }.map { Int($0.rounded()) },
                rpe: value(row, rpeCol).flatMap(Format.parseNumber)))
        }
        return out
    }

    /// ISO 8601 (Forge) and the usual human formats ("30 Nov 2026, 18:05", "2026-11-30 18:05:00").
    static func parseDate(_ text: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: text) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: text) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        for format in ["d MMM yyyy, HH:mm", "d MMM yyyy HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "dd/MM/yyyy HH:mm",
                       "MMM d, yyyy, h:mm a", "yyyy-MM-dd'T'HH:mm:ss"] {
            f.dateFormat = format
            if let d = f.date(from: text) { return d }
        }
        return nil
    }

    /// "Bench Press (Barbell)" vs "Barbell Bench Press": same words in any order.
    private static func fuzzyTemplate(_ name: String, in templates: [ExerciseTemplate]) -> ExerciseTemplate? {
        func words(_ s: String) -> Set<String> {
            Set(ExerciseTemplate.searchKey(for: s).split { !$0.isLetter && !$0.isNumber }.map(String.init))
        }
        let want = words(name)
        guard !want.isEmpty else { return nil }
        return templates.first { words($0.title) == want }
    }

    private static func createImportedExercise(_ db: Database, title: String, sample: [ImportedSet]) throws -> ExerciseTemplate {
        let hasWeight = sample.contains { ($0.weightKg ?? 0) > 0 }
        let hasReps = sample.contains { $0.reps != nil }
        let hasDistance = sample.contains { $0.distanceM != nil }
        let hasTime = sample.contains { $0.durationS != nil }
        let type: ExerciseType = hasDistance && hasTime ? .distanceDuration
            : hasWeight && hasReps ? .weightReps
            : hasWeight && hasTime ? .weightDuration
            : hasTime ? .duration
            : .bodyweightReps
        let now = Date()
        let t = ExerciseTemplate(id: newID(), title: title, type: type, primaryMuscle: .other, equipment: .other,
                                 isCustom: true, instructions: nil, pinnedNote: nil, restSeconds: nil, archivedAt: nil,
                                 searchKey: ExerciseTemplate.searchKey(for: title), createdAt: now, updatedAt: now)
        try t.insert(db, onConflict: .ignore)
        return try ExerciseTemplate.filter(Column("is_custom") == true && Column("title") == title).fetchOne(db) ?? t
    }
}
