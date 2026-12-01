import XCTest
@testable import Liftlog

/// The last must-haves and the fixes taken from user reviews (replica/fixes.md).
final class ReviewFixesTests: XCTestCase {
    var db: AppDatabase!

    override func setUpWithError() throws {
        db = try AppDatabase.testDatabase()
    }

    func testSetsMoveWithinTheirExercise() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_deadlift"], to: w.id)
        let e = try XCTUnwrap(try db.activeWorkout()).exercises[0]
        var first = e.sets[0]; first.weightKg = 100; try db.saveSet(first)
        var second = try db.addSet(to: e.id); second.weightKg = 60; try db.saveSet(second)
        try db.moveSet(second.id, by: -1)
        XCTAssertEqual(try XCTUnwrap(try db.activeWorkout()).exercises[0].sets.map(\.weightKg), [60, 100])
    }

    func testExercisesReorderByDrag() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_deadlift", "barbell_row", "lat_pulldown"], to: w.id)
        let ids = try XCTUnwrap(try db.activeWorkout()).exercises.map(\.id)
        try db.reorderExercises(workoutId: w.id, ids: [ids[2], ids[0], ids[1]])
        XCTAssertEqual(try XCTUnwrap(try db.activeWorkout()).exercises.map(\.template.id),
                       ["lat_pulldown", "barbell_deadlift", "barbell_row"])
    }

    func testRoutineShowsWhenItWasLastDone() throws {
        let squat = try XCTUnwrap(try db.exercise(id: "barbell_back_squat"))
        let id = try db.saveRoutine(RoutineDraft(title: "Legs", exercises: [.init(template: squat, sets: [.init(weightKg: 100, reps: 5)])]))
        XCTAssertNil(try db.routineSections().first?.routines.first?.lastDone)
        let w = try db.startWorkout(fromRoutine: id)
        var s = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[0]
        s.completed = true
        try db.saveSet(s)
        try db.finishWorkout(id: w.id, title: "", notes: nil, start: w.startTime, end: Date())
        XCTAssertNotNil(try db.routineSections().first?.routines.first?.lastDone)
    }

    func testForgottenWorkoutEndsAtTheLastSet() throws {
        let start = Date().addingTimeInterval(-5 * 3600)
        let w = try db.startEmptyWorkout(at: start)
        try db.addExercises(["push_up"], to: w.id)
        var s = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[0]
        s.reps = 20; s.completed = true; s.completedAt = start.addingTimeInterval(40 * 60)
        try db.saveSet(s)
        let session = WorkoutSession(db: db)
        XCTAssertTrue(session.looksAbandoned)
        session.finishAtLastActivity()
        let saved = try XCTUnwrap(try db.workoutDetail(id: w.id))
        XCTAssertEqual(saved.workout.elapsedSeconds(), 40 * 60)
    }

    func testLibraryIsTheRankedCatalogue() throws {
        // The built-in library is the 40 ranked exercises; stretches and cardio are now custom exercises you add.
        let builtIn = try db.exercises().filter { !$0.isCustom }
        XCTAssertEqual(builtIn.count, 40)
        XCTAssertTrue(builtIn.allSatisfy(\.isRanked))
        XCTAssertTrue(try db.exercises(matching: "thread the needle").isEmpty)
    }

    func testOnboardingIsAskedOnce() throws {
        XCTAssertNil(try db.settings().onboardedAt)
        let session = WorkoutSession(db: db)
        var s = session.settings
        s.onboardedAt = Date()
        session.updateSettings(s)
        XCTAssertNotNil(try db.settings().onboardedAt)
    }
}
