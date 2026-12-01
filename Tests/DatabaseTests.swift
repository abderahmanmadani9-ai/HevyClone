import XCTest
@testable import Liftlog

/// Runs the real schema and repositories against an in-memory SQLite database.
final class DatabaseTests: XCTestCase {
    var db: AppDatabase!

    override func setUpWithError() throws {
        db = try AppDatabase.testDatabase()
    }

    func testSchemaAndSeedLibraryLoad() throws {
        XCTAssertEqual(try db.exerciseCount(), 42, "40 ranked exercises + the 2 test customs")
        let settings = try db.settings()
        XCTAssertEqual(settings.weightUnit, .kg)
        XCTAssertEqual(settings.defaultRestSeconds, 90)
    }

    func testSearchMatchesWordsInAnyOrderAndFilters() throws {
        let bench = try db.exercises(matching: "press bench")
        XCTAssertTrue(bench.contains { $0.id == "barbell_bench_press" })
        let chestDumbbell = try db.exercises(muscle: .chest, equipment: .dumbbell)
        XCTAssertFalse(chestDumbbell.isEmpty)
        XCTAssertTrue(chestDumbbell.allSatisfy { $0.equipment == .dumbbell })
        // A secondary muscle counts too: the barbell bench press works the triceps.
        XCTAssertTrue(try db.exercises(muscle: .triceps).contains { $0.id == "barbell_bench_press" })
        XCTAssertTrue(try db.exercises(matching: "zzzz").isEmpty)
    }

    func testOnlyOneWorkoutCanRun() throws {
        _ = try db.startEmptyWorkout()
        XCTAssertThrowsError(try db.startEmptyWorkout()) { error in
            XCTAssertEqual(error as? WorkoutError, .alreadyRunning)
        }
    }

    func testFullLoopLogsAndSavesAWorkout() throws {
        let start = Date().addingTimeInterval(-3600)
        let w = try db.startEmptyWorkout(at: start)
        try db.addExercises(["barbell_bench_press", "plank"], to: w.id)

        var active = try XCTUnwrap(try db.activeWorkout())
        XCTAssertEqual(active.exercises.count, 2)
        let bench = active.exercises[0]
        XCTAssertEqual(bench.item.restSeconds, 180, "a ranked exercise takes its catalogue rest timer")
        XCTAssertEqual(active.exercises[1].item.restSeconds, 90, "other exercises take the app default")
        XCTAssertEqual(bench.sets.count, 1)

        var set = bench.sets[0]
        set.weightKg = 100
        set.reps = 5
        set.completed = true
        try db.saveSet(set)
        _ = try db.addSet(to: bench.id)   // left unticked: must be dropped on save

        try db.finishWorkout(id: w.id, title: "", notes: "  ", start: start, end: start.addingTimeInterval(3000))

        XCTAssertNil(try db.activeWorkout())
        let history = try db.finishedWorkouts()
        XCTAssertEqual(history.count, 1)
        let card = history[0]
        XCTAssertEqual(card.volumeKg, 500)
        XCTAssertEqual(card.setCount, 1)
        XCTAssertEqual(card.durationSeconds, 3000)
        XCTAssertEqual(card.exerciseNames, ["Barbell Bench Press"], "the plank had no ticked set and is removed")
        XCTAssertFalse(card.title.isEmpty, "an empty name gets a default one")

        active = try XCTUnwrap(try db.workoutDetail(id: w.id))
        XCTAssertEqual(active.allSets.count, 1)
        XCTAssertNil(active.workout.notes, "blank notes are stored as nothing")
    }

    func testCannotSaveWithoutATickedSet() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_deadlift"], to: w.id)
        XCTAssertThrowsError(try db.finishWorkout(id: w.id, title: "x", notes: nil, start: w.startTime, end: Date())) { error in
            XCTAssertEqual(error as? WorkoutError, .noCompletedSets)
        }
        XCTAssertNotNil(try db.activeWorkout(), "the workout is still running after a refused save")
    }

    func testPreviousValuesComeFromTheLastSession() throws {
        // Session 1: a warm-up and two working sets.
        let t1 = Date().addingTimeInterval(-86_400)
        let w1 = try db.startEmptyWorkout(at: t1)
        try db.addExercises(["barbell_back_squat"], to: w1.id)
        let ex1 = try XCTUnwrap(try db.activeWorkout()).exercises[0]
        var s0 = ex1.sets[0]
        s0.type = .warmup; s0.weightKg = 60; s0.reps = 8; s0.completed = true
        try db.saveSet(s0)
        for weight in [120.0, 125.0] {
            var s = try db.addSet(to: ex1.id)
            s.weightKg = weight; s.reps = 5; s.completed = true
            try db.saveSet(s)
        }
        try db.finishWorkout(id: w1.id, title: "Legs", notes: nil, start: t1, end: t1.addingTimeInterval(1800))

        // Session 2: the exercise starts with the same number and types of sets, empty values.
        let w2 = try db.startEmptyWorkout()
        try db.addExercises(["barbell_back_squat"], to: w2.id)
        let ex2 = try XCTUnwrap(try db.activeWorkout()).exercises[0]
        XCTAssertEqual(ex2.sets.map(\.type), [.warmup, .normal, .normal])
        XCTAssertTrue(ex2.sets.allSatisfy { $0.weightKg == nil && !$0.completed })
        XCTAssertEqual(ex2.previous.map(\.weightKg), [60, 120, 125])

        // The session model matches warm-ups to warm-ups and fills an empty row on tick.
        let session = WorkoutSession(db: db)
        let bundle = try XCTUnwrap(session.bundle)
        let second = bundle.exercises[0].sets[1]
        XCTAssertEqual(session.previousMatch(for: second, in: bundle.exercises[0])?.weightKg, 120)
        session.toggleSet(second.id)
        let ticked = try XCTUnwrap(session.bundle?.exercises[0].sets[1])
        XCTAssertTrue(ticked.completed)
        XCTAssertEqual(ticked.weightKg, 120)
        XCTAssertEqual(ticked.reps, 5)
        XCTAssertNotNil(session.restEndsAt, "ticking starts the rest timer")
        session.skipRest()
        XCTAssertNil(session.restEndsAt)
    }

    func testRestTimerSurvivesARelaunch() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["pull_up"], to: w.id)
        let end = Date().addingTimeInterval(120)
        let exerciseId = try XCTUnwrap(try db.activeWorkout()).exercises[0].id
        try db.saveRest(workoutId: w.id, endsAt: end, exerciseId: exerciseId)

        let relaunched = WorkoutSession(db: db)
        let restored = try XCTUnwrap(relaunched.restEndsAt)
        XCTAssertEqual(restored.timeIntervalSince1970, end.timeIntervalSince1970, accuracy: 0.01)
    }

    func testDeletingAWorkoutRemovesItsSets() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["push_up"], to: w.id)
        var s = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[0]
        s.reps = 20; s.completed = true
        try db.saveSet(s)
        try db.finishWorkout(id: w.id, title: "Push-ups", notes: nil, start: w.startTime, end: Date())
        try db.deleteWorkout(id: w.id)
        XCTAssertEqual(try db.finishedWorkoutCount(), 0)
        XCTAssertNil(try db.workoutDetail(id: w.id))
    }

    func testMoveAndRemoveExercisesKeepPositionsTidy() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_deadlift", "barbell_row", "lat_pulldown"], to: w.id)
        var ex = try XCTUnwrap(try db.activeWorkout()).exercises
        try db.moveExercise(ex[2].id, by: -1)
        ex = try XCTUnwrap(try db.activeWorkout()).exercises
        XCTAssertEqual(ex.map(\.template.id), ["barbell_deadlift", "lat_pulldown", "barbell_row"])
        try db.removeExercise(ex[0].id)
        ex = try XCTUnwrap(try db.activeWorkout()).exercises
        XCTAssertEqual(ex.map(\.item.position), [0, 1])
    }
}
