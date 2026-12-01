import XCTest
@testable import Liftlog

/// Profile metrics, recovery model, overload suggestions, body log and localisation.
final class CoachingTests: XCTestCase {
    var db: AppDatabase!

    override func setUpWithError() throws {
        db = try AppDatabase.testDatabase()
    }

    private func set(_ kg: Double, _ reps: Int, type: SetType = .normal) -> WorkoutSet {
        WorkoutSet(id: UUID().uuidString, workoutExerciseId: "e", position: 0, type: type, weightKg: kg, reps: reps, completed: true)
    }

    func testBMIAndRelativeStrength() throws {
        XCTAssertEqual(try XCTUnwrap(BodyMetrics.bmi(weightKg: 80, heightCm: 180)), 24.69, accuracy: 0.01)
        XCTAssertNil(BodyMetrics.bmi(weightKg: 80, heightCm: 0))
        XCTAssertEqual(BodyMetrics.relativeStrength(oneRepMaxKg: 120, bodyWeightKg: 80), 1.5)
    }

    func testRecoveryFadesAndBigMusclesTakeLonger() {
        let now = Date()
        let loads = [Recovery.Load(muscle: .quadriceps, sets: 10, date: now.addingTimeInterval(-3600)),
                     Recovery.Load(muscle: .biceps, sets: 10, date: now.addingTimeInterval(-3600))]
        let status = Recovery.status(loads, now: now)
        let quads = try? XCTUnwrap(status.first { $0.muscle == .quadriceps })
        let biceps = try? XCTUnwrap(status.first { $0.muscle == .biceps })
        XCTAssertNotNil(quads); XCTAssertNotNil(biceps)
        XCTAssertGreaterThan(quads!.hoursToReady, biceps!.hoursToReady)
        let later = Recovery.status(loads, now: now.addingTimeInterval(7 * 86_400))
        XCTAssertTrue(later.isEmpty, "a week later everything is recovered")
    }

    func testDoubleProgression() {
        let all12 = [set(60, 12), set(60, 12), set(60, 12, type: .warmup)]
        let up = Overload.suggest(lastSession: all12, type: .weightReps, primary: .chest, equipment: .barbell, unit: .kg)
        XCTAssertEqual(up, Overload.Suggestion(weightKg: 62.5, reps: 6, increased: true))
        let legs = Overload.suggest(lastSession: [set(100, 12)], type: .weightReps, primary: .quadriceps, equipment: .barbell, unit: .kg)
        XCTAssertEqual(legs?.weightKg, 105)
        let notYet = Overload.suggest(lastSession: [set(60, 10), set(60, 8)], type: .weightReps, primary: .chest, equipment: .barbell, unit: .kg)
        XCTAssertEqual(notYet, Overload.Suggestion(weightKg: 60, reps: 9, increased: false))
        XCTAssertNil(Overload.suggest(lastSession: [set(0, 10)], type: .bodyweightReps, primary: .chest, equipment: .noEquipment, unit: .kg))
        let ranged = Overload.suggest(lastSession: [set(40, 8)], type: .weightReps, primary: .shoulders, equipment: .dumbbell,
                                      range: 6...8, unit: .kg)
        XCTAssertEqual(ranged, Overload.Suggestion(weightKg: 42, reps: 6, increased: true))
    }

    func testMigrationSetsBlackThemeAndProfileFields() throws {
        var s = try db.settings()
        XCTAssertEqual(s.theme, .dark)
        XCTAssertNil(s.heightCm)
        s.heightCm = 180; s.birthYear = 1995; s.sex = .male
        try db.saveSettings(s)
        let back = try db.settings()
        XCTAssertEqual(back.heightCm, 180)
        XCTAssertEqual(back.sex, .male)
        XCTAssertNotNil(back.age)
    }

    func testBodyLogOnePerDayAndLatestWeight() throws {
        let today = BodyMeasurement.key(for: Date())
        try db.saveMeasurement(BodyMeasurement(date: today, weightKg: 80))
        try db.saveMeasurement(BodyMeasurement(date: today, weightKg: 79.5, fatPercent: 15))
        try db.saveMeasurement(BodyMeasurement(date: "2026-01-01", weightKg: 85))
        XCTAssertEqual(try db.measurements().count, 2)
        XCTAssertEqual(try db.latestBodyWeightKg(), 79.5)
        try db.deleteMeasurement(date: today)
        XCTAssertEqual(try db.latestBodyWeightKg(), 85)
    }

    func testTopLiftsUseEstimatedOneRepMax() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_bench_press"], to: w.id)
        var s = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[0]
        s.weightKg = 100; s.reps = 5; s.completed = true
        try db.saveSet(s)
        try db.finishWorkout(id: w.id, title: "", notes: nil, start: w.startTime, end: Date())
        let lift = try XCTUnwrap(try db.topLifts().first)
        XCTAssertEqual(lift.oneRepMaxKg, 116.67, accuracy: 0.01)
        XCTAssertFalse(try db.recoveryLoads().isEmpty)
    }

    func testFrenchStringsShipWithTheApp() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "fr", ofType: "lproj"))
        let fr = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(fr.localizedString(forKey: "Start an empty workout", value: nil, table: nil), "Démarrer une séance vide")
        XCTAssertEqual(fr.localizedString(forKey: "Chest", value: nil, table: nil), "Pectoraux")
    }
}
