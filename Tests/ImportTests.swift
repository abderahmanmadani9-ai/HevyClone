import XCTest
@testable import Liftlog

/// CSV import: what Forge exports comes back identical, twice-imported files don't duplicate.
final class ImportTests: XCTestCase {
    @discardableResult
    private func log(_ db: AppDatabase, _ items: [(String, Double?, Int?, Int?)], daysAgo: Double, title: String) throws -> String {
        let start = Date().addingTimeInterval(-daysAgo * 86_400)
        let w = try db.startEmptyWorkout(at: start)
        try db.addExercises(Array(Set(items.map(\.0))).sorted(), to: w.id)
        let bundle = try XCTUnwrap(try db.activeWorkout())
        for e in bundle.exercises {
            let mine = items.filter { $0.0 == e.template.id }
            for (i, it) in mine.enumerated() {
                var s: WorkoutSet
                if i < e.sets.count { s = e.sets[i] } else { s = try db.addSet(to: e.id) }
                s.type = .normal; s.weightKg = it.1; s.reps = it.2; s.durationS = it.3; s.completed = true
                try db.saveSet(s)
            }
        }
        try db.finishWorkout(id: w.id, title: title, notes: "felt good, \"strong\"", start: start, end: start.addingTimeInterval(3000))
        return w.id
    }

    func testExportThenImportRestoresEverything() throws {
        let source = try AppDatabase.testDatabase()
        try log(source, [("barbell_bench_press", 100, 5, nil), ("barbell_bench_press", 105, 3, nil), ("plank", nil, nil, 60)],
                daysAgo: 3, title: "Push, heavy")
        try log(source, [("barbell_back_squat", 120, 5, nil)], daysAgo: 1, title: "Legs")
        let url = try source.exportCSV(settings: .defaults)
        let text = try String(contentsOf: url, encoding: .utf8)

        let fresh = try AppDatabase.testDatabase()
        let summary = try fresh.importCSV(text)
        XCTAssertEqual(summary.workoutsImported, 2)
        XCTAssertEqual(summary.setsImported, 4)
        XCTAssertEqual(summary.exercisesCreated, 0, "built-in exercises are matched by name")

        let before = try source.finishedWorkouts()
        let after = try fresh.finishedWorkouts()
        XCTAssertEqual(after.map(\.title), before.map(\.title))
        XCTAssertEqual(after.map(\.volumeKg), before.map(\.volumeKg))
        XCTAssertEqual(after.map(\.setCount), before.map(\.setCount))
        for (a, b) in zip(after, before) {
            XCTAssertEqual(a.startTime.timeIntervalSince1970, b.startTime.timeIntervalSince1970, accuracy: 1)
        }
        let push = try XCTUnwrap(try fresh.workoutDetail(id: try XCTUnwrap(after.last?.id)))
        XCTAssertEqual(push.workout.notes, "felt good, \"strong\"")
        XCTAssertEqual(push.exercises.first { $0.template.id == "plank" }?.sets.first?.durationS, 60)

        // Importing the same file again adds nothing.
        let again = try fresh.importCSV(text)
        XCTAssertEqual(again.workoutsImported, 0)
        XCTAssertEqual(again.workoutsSkipped, 2)
        XCTAssertEqual(try fresh.finishedWorkoutCount(), 2)
    }

    func testPoundExportsAreConvertedBack() throws {
        let source = try AppDatabase.testDatabase()
        try log(source, [("barbell_deadlift", WeightUnit.lbs.toKg(315), 3, nil)], daysAgo: 2, title: "Pull")
        var settings = AppSettings.defaults
        settings.weightUnit = .lbs
        let text = try String(contentsOf: try source.exportCSV(settings: settings), encoding: .utf8)
        XCTAssertTrue(text.contains("weight_lb"))
        let fresh = try AppDatabase.testDatabase()
        try fresh.importCSV(text)
        let w = try XCTUnwrap(try fresh.finishedWorkouts().first)
        let set = try XCTUnwrap(try fresh.workoutDetail(id: w.id)?.allSets.first)
        XCTAssertEqual(WeightUnit.lbs.fromKg(set.weightKg ?? 0), 315, accuracy: 0.01)
    }

    func testHevyStyleExportAndUnknownExercises() throws {
        let csv = """
        "title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
        "Morning Push","30 Nov 2026, 07:30","30 Nov 2026, 08:30","","Bench Press (Barbell)","","",0,"warmup",60,10,,,
        "Morning Push","30 Nov 2026, 07:30","30 Nov 2026, 08:30","","Bench Press (Barbell)","","",1,"normal",100,5,,,8.5
        "Morning Push","30 Nov 2026, 07:30","30 Nov 2026, 08:30","","Zottman Curl (Dumbbell)","","",0,"normal",12,10,,,
        """
        let db = try AppDatabase.testDatabase()
        let s = try db.importCSV(csv)
        XCTAssertEqual(s.workoutsImported, 1)
        XCTAssertEqual(s.setsImported, 3)
        XCTAssertEqual(s.exercisesCreated, 1, "an exercise Forge doesn't have becomes a custom one")
        let w = try XCTUnwrap(try db.workoutDetail(id: try XCTUnwrap(try db.finishedWorkouts().first).id))
        XCTAssertEqual(w.exercises.first?.sets.map(\.type), [.warmup, .normal])
        XCTAssertEqual(w.exercises.first?.sets.last?.rpe, 8.5)
        XCTAssertEqual(w.exercises.last?.template.isCustom, true)
    }

    func testRepeatedWorkoutNamesBecomeRoutines() throws {
        let csv = """
        "title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
        "Push A","20 Nov 2026, 07:30","20 Nov 2026, 08:30","","Bench Press (Barbell)","","",0,"normal",90,5,,,
        "Push A","27 Nov 2026, 07:30","27 Nov 2026, 08:30","","Bench Press (Barbell)","","",0,"normal",95,5,,,
        "Push A","27 Nov 2026, 07:30","27 Nov 2026, 08:30","","Lateral Raise (Dumbbell)","","",0,"normal",10,12,,,
        "Legs once","28 Nov 2026, 07:30","28 Nov 2026, 08:30","","Squat (Barbell)","","",0,"normal",120,5,,,
        "Morning Workout","29 Nov 2026, 07:30","29 Nov 2026, 08:30","","Squat (Barbell)","","",0,"normal",120,5,,,
        "Morning Workout","30 Nov 2026, 07:30","30 Nov 2026, 08:30","","Squat (Barbell)","","",0,"normal",125,5,,,
        """
        let db = try AppDatabase.testDatabase()
        let s = try db.importCSV(csv)
        XCTAssertEqual(s.workoutsImported, 5)
        XCTAssertEqual(s.routinesCreated, 1, "only Push A: named twice and not a generic name")
        let routines = try db.routineSections().flatMap(\.routines)
        let push = try XCTUnwrap(routines.first { $0.routine.title == "Push A" })
        let draft = try XCTUnwrap(try db.routineDraft(id: push.routine.id))
        XCTAssertEqual(draft.exercises.map(\.template.id), ["barbell_bench_press", "dumbbell_lateral_raise"], "from the latest Push A")
        XCTAssertEqual(draft.exercises.first?.sets.first?.weightKg, 95)
        let linked = try db.writer.read { d in
            try Int.fetchOne(d, sql: "SELECT COUNT(*) FROM workout WHERE routine_id = ?", arguments: [push.routine.id])
        }
        XCTAssertEqual(linked, 2)
        // Importing again creates nothing new.
        XCTAssertEqual(try db.importCSV(csv).routinesCreated, 0)
    }

    func testRoutinesCanBeCreatedFromHistory() throws {
        let db = try AppDatabase.testDatabase()
        try log(db, [("barbell_row", 60, 8, nil)], daysAgo: 6, title: "Pull B")
        try log(db, [("barbell_row", 65, 8, nil), ("lat_pulldown", 50, 10, nil)], daysAgo: 2, title: "Pull B")
        try log(db, [("barbell_back_squat", 100, 5, nil)], daysAgo: 1, title: "Legs")
        XCTAssertEqual(try db.createRoutinesFromHistory(), 1, "Pull B is the only name done twice")
        let routine = try XCTUnwrap(try db.routineSections().flatMap(\.routines).first { $0.routine.title == "Pull B" })
        XCTAssertEqual(try db.routineDraft(id: routine.routine.id)?.exercises.count, 2, "built from the latest Pull B")
        XCTAssertEqual(try db.createRoutinesFromHistory(), 0, "already there")
    }

    func testRejectsAFileThatIsNotAnExport() throws {
        let db = try AppDatabase.testDatabase()
        XCTAssertThrowsError(try db.importCSV("name,age\nbob,3\n"))
        XCTAssertEqual(try db.finishedWorkoutCount(), 0)
    }

    func testParserHandlesQuotesCommasAndNewlines() {
        let rows = CSVParser.rows("a,\"b,c\",\"say \"\"hi\"\"\"\n\"multi\nline\",x,\n")
        XCTAssertEqual(rows, [["a", "b,c", "say \"hi\""], ["multi\nline", "x", ""]])
    }
}
