import XCTest
import GRDB
@testable import Liftlog

/// Exercise photos, stagnation-aware overload, and that updating the app keeps existing data.
final class PhotosOverloadTests: XCTestCase {
    private func set(_ kg: Double, _ reps: Int) -> WorkoutSet {
        WorkoutSet(id: UUID().uuidString, workoutExerciseId: "e", position: 0, type: .normal, weightKg: kg, reps: reps, completed: true)
    }

    // MARK: Overload with history

    func testStillProgressingAddsARep() {
        let history = [[set(80, 6)], [set(80, 7)], [set(80, 8)]]
        let s = Overload.analyze(history: history, type: .weightReps, primary: .chest, equipment: .barbell, unit: .kg)
        XCTAssertEqual(s, Overload.Suggestion(weightKg: 80, reps: 9, increased: false))
        XCTAssertEqual(s?.reason, .progressing)
    }

    func testThreeFlatSessionsGiveASmallJump() {
        let history = [[set(80, 8)], [set(80, 8)], [set(80, 8)]]
        let s = Overload.analyze(history: history, type: .weightReps, primary: .chest, equipment: .barbell, unit: .kg)
        XCTAssertEqual(s?.reason, .stalled(3))
        XCTAssertEqual(s?.weightKg ?? 0, 81.25, accuracy: 0.01)
        XCTAssertEqual(s?.reps, 7)
    }

    func testFiveFlatSessionsGiveALighterWeek() {
        let history = Array(repeating: [set(100, 6)], count: 5)
        let s = Overload.analyze(history: history, type: .weightReps, primary: .quadriceps, equipment: .barbell, unit: .kg)
        XCTAssertEqual(s?.reason, .deload(5))
        XCTAssertEqual(s?.weightKg ?? 0, 90, accuracy: 0.01)
        XCTAssertEqual(s?.reps, 8)
    }

    func testTopOfRangeStillWinsOverStagnation() {
        let history = Array(repeating: [set(60, 12), set(60, 12)], count: 4)
        let s = Overload.analyze(history: history, type: .weightReps, primary: .chest, equipment: .barbell, unit: .kg)
        XCTAssertEqual(s?.reason, .topOfRange)
        XCTAssertEqual(s?.weightKg ?? 0, 62.5, accuracy: 0.01)
    }

    func testANewBestResetsTheStagnationCount() {
        let history = [[set(80, 8)], [set(80, 8)], [set(85, 8)], [set(85, 8)]]
        let s = Overload.analyze(history: history, type: .weightReps, primary: .chest, equipment: .barbell, unit: .kg)
        XCTAssertEqual(s?.reason, .progressing, "only one flat session since the new best")
    }

    func testPoundUsersGetRoundPoundSteps() {
        let lb = WeightUnit.lbs
        let history = Array(repeating: [set(lb.toKg(135), 8)], count: 3)
        let s = Overload.analyze(history: history, type: .weightReps, primary: .chest, equipment: .barbell, unit: lb)
        XCTAssertEqual(lb.fromKg(s?.weightKg ?? 0), 137.5, accuracy: 0.01)
    }

    // MARK: Photos

    func testBundledPhotosShipAndOwnPhotoIsKept() throws {
        XCTAssertTrue(ExercisePhotos.hasBundledPhoto("barbell_bench_press"))
        XCTAssertFalse(ExercisePhotos.hasBundledPhoto("band_curl"))
        let db = try AppDatabase.inMemory()
        try db.setExercisePhoto("mine.jpg", forTemplate: "barbell_bench_press")
        try db.writer.write { try Seed.sync($0) }
        XCTAssertEqual(try db.exercise(id: "barbell_bench_press")?.imagePath, "mine.jpg", "a library update keeps your photo")
        try db.setExercisePhoto(nil, forTemplate: "barbell_bench_press")
        XCTAssertNil(try db.exercise(id: "barbell_bench_press")?.imagePath)
    }

    // MARK: Updating the app keeps data

    func testUpdatingFromAnOlderVersionKeepsWorkouts() throws {
        // A database as the first released version left it (migrations up to v2), with a workout in it.
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v2-app-meta")
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO workout (id, title, start_time, end_time, is_in_progress) VALUES
                  ('w1', 'Old workout', '2026-11-28 10:00:00.000', '2026-11-28 11:00:00.000', 0);
                INSERT INTO workout_exercise (id, workout_id, exercise_template_id, position) VALUES ('e1', 'w1', 'barbell_bench_press', 0);
                INSERT INTO workout_set (id, workout_exercise_id, position, weight_kg, reps, completed) VALUES ('s1', 'e1', 0, 100, 5, 1);
                UPDATE settings SET weight_unit = 'lbs';
                """)
        }
        // Opening it with the current app runs the newer migrations and the library sync.
        let db = try AppDatabase(queue)
        let history = try db.finishedWorkouts()
        XCTAssertEqual(history.map(\.title), ["Old workout"])
        XCTAssertEqual(history.first?.volumeKg, 500)
        XCTAssertEqual(try db.settings().weightUnit, .lbs, "settings survive")
        XCTAssertEqual(try db.settings().theme, .dark)
        XCTAssertNotNil(try db.exercise(id: "barbell_bench_press"))
    }
}
