import XCTest
@testable import Liftlog

final class DomainTests: XCTestCase {
    func testPoundsRoundTripExactly() {
        let kg = WeightUnit.lbs.toKg(225)
        XCTAssertEqual(WeightUnit.lbs.fromKg(kg), 225, accuracy: 1e-9)
        XCTAssertEqual(WeightUnit.kg.toKg(100), 100)
    }

    func testParsesBothDecimalSeparators() {
        XCTAssertEqual(Format.parseNumber("102.5"), 102.5)
        XCTAssertEqual(Format.parseNumber("102,5"), 102.5)
        XCTAssertNil(Format.parseNumber(""))
        XCTAssertNil(Format.parseNumber("abc"))
    }

    func testDurationParsingAndFormatting() {
        XCTAssertEqual(Format.parseDuration("1:30"), 90)
        XCTAssertEqual(Format.parseDuration("45"), 45)
        XCTAssertEqual(Format.parseDuration("1:01:40"), 3700)
        XCTAssertNil(Format.parseDuration("1:"))
        XCTAssertNil(Format.parseDuration("1:75"))
        XCTAssertEqual(Format.duration(90), "1:30")
        XCTAssertEqual(Format.duration(3700), "1:01:40")
        XCTAssertEqual(Format.workoutLength(3700), "1h 1min")
    }

    func testVolumeSkipsWarmupsUnfinishedAndAssisted() {
        let done = WorkoutSet(id: "a", workoutExerciseId: "e", position: 0, weightKg: 100, reps: 5, completed: true)
        let warm = WorkoutSet(id: "b", workoutExerciseId: "e", position: 1, type: .warmup, weightKg: 40, reps: 10, completed: true)
        let open = WorkoutSet(id: "c", workoutExerciseId: "e", position: 2, weightKg: 100, reps: 5, completed: false)
        let assisted = WorkoutSet(id: "d", workoutExerciseId: "e", position: 3, weightKg: -20, reps: 8, completed: true)
        let sets = [done, warm, open, assisted]
        XCTAssertEqual(Metrics.volume(of: sets), 500)
        XCTAssertEqual(Metrics.volume(of: sets, includeWarmups: true), 900)
        XCTAssertEqual(Metrics.countedSets(sets), 2)
        XCTAssertEqual(Metrics.countedSets(sets, includeWarmups: true), 3)
    }

    func testEpleyOneRepMax() throws {
        XCTAssertEqual(try XCTUnwrap(Metrics.estimatedOneRepMax(weightKg: 100, reps: 5)), 116.666, accuracy: 0.01)
        // Same formula as the ranks: 1 rep is not the weight itself, high reps are capped at 30.
        XCTAssertEqual(try XCTUnwrap(Metrics.estimatedOneRepMax(weightKg: 100, reps: 1)), 103.333, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(Metrics.estimatedOneRepMax(weightKg: 100, reps: 13)), 143.333, accuracy: 0.01)
        XCTAssertEqual(Metrics.estimatedOneRepMax(weightKg: 100, reps: 45), 200)
        XCTAssertNil(Metrics.estimatedOneRepMax(weightKg: 0, reps: 5))
    }

    func testExerciseTypeFields() {
        XCTAssertEqual(ExerciseType.weightReps.fields, [.weight, .reps])
        XCTAssertEqual(ExerciseType.duration.fields, [.duration])
        XCTAssertEqual(ExerciseType.distanceDuration.fields, [.distance, .duration])
        let s = WorkoutSet(id: "x", workoutExerciseId: "e", position: 0, reps: 10)
        XCTAssertTrue(s.isComplete(for: .bodyweightReps))
        XCTAssertFalse(s.isComplete(for: .weightReps))
    }
}
