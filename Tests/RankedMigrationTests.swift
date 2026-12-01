import XCTest
import GRDB
@testable import Liftlog

/// Moving a database from the 179-exercise library to the ranked catalogue, body weight on save,
/// rank overview and live rank-ups.
final class RankedMigrationTests: XCTestCase {

    /// A database as version 0.1 left it (migrations up to v3) with history on old built-in ids.
    private func oldDatabase() throws -> DatabaseQueue {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v3-profile-dark")
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO exercise_template (id, title, type, primary_muscle, equipment, is_custom, search_key, pinned_note) VALUES
                  ('deadlift', 'Deadlift (Barbell)', 'weight_reps', 'lower_back', 'barbell', 0, 'deadlift (barbell)', 'Belt on'),
                  ('weighted_pull_up', 'Pull-Up (Weighted)', 'weight_reps', 'lats', 'other', 0, 'pull-up (weighted)', NULL),
                  ('plank', 'Plank', 'duration', 'abdominals', 'none', 0, 'plank', NULL),
                  ('arnold_press', 'Arnold Press (Dumbbell)', 'weight_reps', 'shoulders', 'dumbbell', 0, 'arnold press', NULL);
                INSERT INTO exercise_template (id, title, type, primary_muscle, equipment, is_custom, search_key) VALUES
                  ('my-plank', 'Plank', 'duration', 'abdominals', 'none', 1, 'plank');
                INSERT INTO body_measurement (date, weight_kg) VALUES ('2026-11-01', 80);
                INSERT INTO workout (id, title, start_time, end_time, is_in_progress) VALUES
                  ('w1', 'Pull day', '2026-11-20 10:00:00.000', '2026-11-20 11:00:00.000', 0),
                  ('w2', 'Pull day', '2026-11-27 10:00:00.000', '2026-11-27 11:00:00.000', 0);
                INSERT INTO workout_exercise (id, workout_id, exercise_template_id, position) VALUES
                  ('e1', 'w1', 'deadlift', 0), ('e2', 'w1', 'weighted_pull_up', 1), ('e3', 'w1', 'plank', 2),
                  ('e4', 'w2', 'deadlift', 0);
                INSERT INTO workout_set (id, workout_exercise_id, position, type, weight_kg, reps, duration_s, completed) VALUES
                  ('s1', 'e1', 0, 'warmup', 60, 5, NULL, 1),
                  ('s2', 'e1', 1, 'normal', 140, 5, NULL, 1),
                  ('s3', 'e2', 0, 'normal', 10, 8, NULL, 1),
                  ('s4', 'e3', 0, 'normal', NULL, NULL, 60, 1),
                  ('s5', 'e4', 0, 'normal', 150, 5, NULL, 1);
                INSERT INTO routine (id, title) VALUES ('r1', 'Core');
                INSERT INTO routine_exercise (id, routine_id, exercise_template_id, position) VALUES ('re1', 'r1', 'plank', 0);
                """)
        }
        return queue
    }

    func testOldLibraryMovesOntoTheCatalogueWithoutLosingHistory() throws {
        let queue = try oldDatabase()
        let db = try AppDatabase(queue)

        XCTAssertNil(try db.exercise(id: "deadlift"), "old id merged away")
        XCTAssertNil(try db.exercise(id: "weighted_pull_up"))
        XCTAssertNil(try db.exercise(id: "arnold_press"), "unused old built-in deleted")

        let deadlift = try XCTUnwrap(try db.exercise(id: "barbell_deadlift"))
        XCTAssertTrue(deadlift.isRanked)
        XCTAssertEqual(deadlift.pinnedNote, "Belt on", "per-exercise note carried over")
        let pull = try XCTUnwrap(try db.exercise(id: "pull_up"))
        XCTAssertEqual(pull.weightInputMode, .bodyweightPlusAdded)
        XCTAssertEqual(pull.type, .bodyweightAssistedReps)

        // Old built-in still used by history and a routine: now a custom, unranked exercise, renamed
        // because a custom "Plank" already exists.
        let plank = try XCTUnwrap(try db.exercise(id: "plank"))
        XCTAssertTrue(plank.isCustom)
        XCTAssertFalse(plank.isRanked)
        XCTAssertNil(plank.archivedAt)
        XCTAssertEqual(plank.title, "Plank (2)")

        let pullDay = try XCTUnwrap(try db.workoutDetail(id: "w1"))
        XCTAssertEqual(pullDay.exercises.map(\.template.id), ["barbell_deadlift", "pull_up", "plank"])
        XCTAssertEqual(pullDay.allSets.count, 4, "every set kept")
        XCTAssertEqual(pullDay.workout.bodyweightKg, 80, "body weight filled from the weigh-in before it")
        XCTAssertEqual(try db.routineDraft(id: "r1")?.exercises.first?.template.id, "plank")

        // Records rebuilt with the new formula: 150 × 5 beats 140 × 5.
        let stats = try XCTUnwrap(try db.exerciseStats(templateId: "barbell_deadlift"))
        XCTAssertEqual(try XCTUnwrap(stats.bests[RecordKey(kind: .best1RM)]?.value), 175, accuracy: 0.001)
        XCTAssertTrue(stats.events.contains { $0.workoutId == "w2" }, "the second workout set records")

        // Ranks: deadlift 175 / 80 = 2.1875 → 500 + (0.2375 / 0.3) × 100 = 579.2 (Platinum III).
        let overview = try db.rankOverview()
        let dl = try XCTUnwrap(overview.exercises.first { $0.templateId == "barbell_deadlift" })
        XCTAssertEqual(dl.bestScore, 579.17, accuracy: 0.01)
        XCTAssertEqual(dl.rank?.title, "Platinum III")
        // Pull-up: (80 + 10) × (1 + 8/30) = 114 → 1.425 → 469.4.
        let pu = try XCTUnwrap(overview.exercises.first { $0.templateId == "pull_up" })
        XCTAssertEqual(pu.bestScore, 469.44, accuracy: 0.01)
        XCTAssertNotNil(overview.muscleScores[.hamstrings])
        XCTAssertNotNil(overview.gsr)
        XCTAssertNil(overview.muscleScores[.chest], "nothing logged: unranked")
    }

    func testResetLibraryPutsTheCatalogueBack() throws {
        let db = try AppDatabase.testDatabase()
        try db.writer.write { d in
            try d.execute(sql: "UPDATE exercise_template SET title = 'Renamed', is_ranked = 0 WHERE id = 'barbell_row'")
            try d.execute(sql: "DELETE FROM exercise_template WHERE id = 'face_pull'")
        }
        try db.resetExerciseLibrary()
        XCTAssertEqual(try db.exercise(id: "barbell_row")?.title, "Barbell Row")
        XCTAssertEqual(try db.exercise(id: "barbell_row")?.isRanked, true)
        XCTAssertNotNil(try db.exercise(id: "face_pull"))
        XCTAssertNotNil(try db.exercise(id: "plank"), "custom exercises stay")
    }

    func testSavingAWorkoutKeepsItsBodyweightAndTheWeighIn() throws {
        let db = try AppDatabase.testDatabase()
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_bench_press"], to: w.id)
        var s = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[0]
        s.weightKg = 100; s.reps = 5; s.completed = true
        try db.saveSet(s)
        try db.finishWorkout(id: w.id, title: "", notes: nil, start: w.startTime, end: Date(), bodyweightKg: 82.5)
        XCTAssertEqual(try db.workoutDetail(id: w.id)?.workout.bodyweightKg, 82.5)
        XCTAssertEqual(try db.latestBodyWeightKg(), 82.5)
        let bench = try XCTUnwrap(try db.rankOverview().exercises.first)
        // 116.67 / 82.5 = 1.414 → 500 + (0.164 / 0.2) × 100 = 582.1.
        XCTAssertEqual(bench.bestScore, 582.07, accuracy: 0.01)
    }

    func testTickingAHeavierSetShowsARankUp() throws {
        let db = try AppDatabase.testDatabase()
        // Earlier workout: 60 × 5 at 80 kg → Silver I.
        let first = try db.startEmptyWorkout(at: Date().addingTimeInterval(-86_400))
        try db.addExercises(["barbell_bench_press"], to: first.id)
        var s = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[0]
        s.weightKg = 60; s.reps = 5; s.completed = true
        try db.saveSet(s)
        try db.finishWorkout(id: first.id, title: "", notes: nil, start: first.startTime,
                             end: first.startTime.addingTimeInterval(3600), bodyweightKg: 80)

        let session = WorkoutSession(db: db)
        session.startEmptyWorkout()
        session.addExercises(["barbell_bench_press"])
        var set = try XCTUnwrap(session.bundle?.exercises[0].sets[0])
        set.weightKg = 100
        set.reps = 5
        session.updateSet(set)
        session.toggleSet(set.id)
        XCTAssertEqual(session.liveRankUps[set.id]?.tier, .diamond)
        XCTAssertTrue(session.banner?.contains("Diamond I") ?? false)
        XCTAssertTrue(session.liveRecords[set.id]?.contains(.best1RM) ?? false)
    }

    func testBodyweightOnlySetCanBeTicked() throws {
        let db = try AppDatabase.testDatabase()
        let session = WorkoutSession(db: db)
        session.startEmptyWorkout()
        session.addExercises(["pull_up"])
        var set = try XCTUnwrap(session.bundle?.exercises[0].sets[0])
        set.reps = 10
        session.updateSet(set)
        session.toggleSet(set.id)
        let ticked = try XCTUnwrap(session.bundle?.exercises[0].sets[0])
        XCTAssertTrue(ticked.completed)
        XCTAssertEqual(ticked.weightKg, 0, "empty added weight = body weight only")
    }
}
