import XCTest
@testable import Liftlog

/// Supersets, calculators, streak, summary, calendar entries, statistics, export and ordering.
final class ShouldHaveTests: XCTestCase {
    var db: AppDatabase!

    override func setUpWithError() throws {
        db = try AppDatabase.testDatabase()
    }

    @discardableResult
    private func logWorkout(_ templates: [String], kg: Double = 100, reps: Int = 5, daysAgo: Double,
                            routineId: String? = nil) throws -> String {
        let start = Date().addingTimeInterval(-daysAgo * 86_400)
        let w = try db.startEmptyWorkout(at: start)
        if let routineId {
            try db.writer.write { db in try db.execute(sql: "UPDATE workout SET routine_id = ? WHERE id = ?", arguments: [routineId, w.id]) }
        }
        try db.addExercises(templates, to: w.id)
        for e in try XCTUnwrap(try db.activeWorkout()).exercises {
            var s = e.sets[0]
            s.type = .normal; s.weightKg = kg; s.reps = reps; s.completed = true
            try db.saveSet(s)
        }
        try db.finishWorkout(id: w.id, title: "W", notes: nil, start: start, end: start.addingTimeInterval(3600))
        return w.id
    }

    // MARK: Pure helpers

    func testPlateMath() {
        let kg: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
        let r = PlateMath.load(target: 102.5, bar: 20, available: kg)
        XCTAssertEqual(r.perSide, [25, 15, 1.25])
        XCTAssertTrue(r.isExact)
        let off = PlateMath.load(target: 101, bar: 20, available: kg)
        XCTAssertFalse(off.isExact)
        XCTAssertEqual(off.total, 100)
        XCTAssertEqual(PlateMath.load(target: 20, bar: 20, available: kg).perSide, [])
        XCTAssertEqual(PlateMath.load(target: 225, bar: 45, available: [45, 35, 25, 10, 5, 2.5]).perSide, [45, 45])
    }

    func testWarmupMath() {
        let steps = [WarmupStep(percent: 40, reps: 10), WarmupStep(percent: 60, reps: 5), WarmupStep(percent: 80, reps: 3)]
        let sets = WarmupMath.sets(working: 100, steps: steps, step: 2.5, minimum: 20)
        XCTAssertEqual(sets.map(\.weight), [40, 60, 80])
        XCTAssertEqual(sets.map(\.reps), [10, 5, 3])
        let light = WarmupMath.sets(working: 30, steps: steps, step: 2.5, minimum: 20)
        XCTAssertEqual(light.map(\.weight), [20, 25], "never under the bar, no duplicates, never at the working weight")
    }

    func testStreakCountsConsecutiveWeeks() {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = TimeZone(identifier: "UTC")!
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12))!   // a Monday
        func daysAgo(_ d: Int) -> Date { cal.date(byAdding: .day, value: -d, to: now)! }
        XCTAssertEqual(Streak.weeks([daysAgo(2), daysAgo(9), daysAgo(16)], calendar: cal, now: now), 3,
                       "this week has nothing yet, so the streak runs up to last week")
        XCTAssertEqual(Streak.weeks([now, daysAgo(2), daysAgo(16)], calendar: cal, now: now), 2, "a missed week breaks it")
        XCTAssertEqual(Streak.weeks([], calendar: cal, now: now), 0)
    }

    func testCSVQuoting() {
        XCTAssertEqual(CSV.line(["a", "b,c", "say \"hi\""]), "a,\"b,c\",\"say \"\"hi\"\"\"")
    }

    // MARK: Supersets and warm-ups

    func testSupersetsJoinLeaveAndStayTogether() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_bench_press", "barbell_back_squat", "barbell_row"], to: w.id)
        var ex = try XCTUnwrap(try db.activeWorkout()).exercises
        try db.joinSuperset(ex[0].id, with: ex[2].id)
        ex = try XCTUnwrap(try db.activeWorkout()).exercises
        XCTAssertEqual(ex.map(\.template.id), ["barbell_back_squat", "barbell_row", "barbell_bench_press"], "members end up side by side")
        XCTAssertNotNil(ex[1].item.supersetGroup)
        XCTAssertEqual(ex[1].item.supersetGroup, ex[2].item.supersetGroup)
        try db.leaveSuperset(ex[2].id)
        ex = try XCTUnwrap(try db.activeWorkout()).exercises
        XCTAssertTrue(ex.allSatisfy { $0.item.supersetGroup == nil }, "a superset of one is dissolved")
    }

    func testSupersetSkipsRestUntilTheRoundEnds() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_bench_press", "barbell_row"], to: w.id)
        let ex = try XCTUnwrap(try db.activeWorkout()).exercises
        try db.joinSuperset(ex[1].id, with: ex[0].id)
        for e in try XCTUnwrap(try db.activeWorkout()).exercises {
            var s = e.sets[0]; s.weightKg = 60; s.reps = 8
            try db.saveSet(s)
        }
        let session = WorkoutSession(db: db)
        let members = try XCTUnwrap(session.bundle).exercises
        session.toggleSet(members[0].sets[0].id)
        XCTAssertNil(session.restEndsAt, "no rest between exercises of a superset")
        XCTAssertEqual(session.scrollTarget, members[1].id)
        session.toggleSet(members[1].sets[0].id)
        XCTAssertNotNil(session.restEndsAt, "rest after the round")
        session.skipRest()
    }

    func testWarmupsAreInsertedAtTheTop() throws {
        let w = try db.startEmptyWorkout()
        try db.addExercises(["barbell_deadlift"], to: w.id)
        let e = try XCTUnwrap(try db.activeWorkout()).exercises[0]
        try db.insertWarmups([.init(weight: 60, reps: 5), .init(weight: 100, reps: 3)], into: e.id)
        let sets = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets
        XCTAssertEqual(sets.map(\.type), [.warmup, .warmup, .normal])
        XCTAssertEqual(sets.map(\.weightKg), [60, 100, nil])
    }

    func testStartTimeCanMoveBackButNotIntoTheFuture() throws {
        let w = try db.startEmptyWorkout()
        let earlier = Date().addingTimeInterval(-1800)
        try db.setStartTime(earlier, workoutId: w.id)
        XCTAssertEqual(try XCTUnwrap(try db.activeWorkout()).workout.startTime.timeIntervalSince1970,
                       earlier.timeIntervalSince1970, accuracy: 0.01)
        try db.setStartTime(Date().addingTimeInterval(3600), workoutId: w.id)
        XCTAssertLessThanOrEqual(try XCTUnwrap(try db.activeWorkout()).workout.startTime, Date())
    }

    // MARK: Past workouts, summary, calendar

    func testPastWorkoutCancelDeletesIt() throws {
        let day = Date().addingTimeInterval(-3 * 86_400)
        let w = try db.createPastWorkout(on: day)
        XCTAssertFalse(w.isInProgress)
        let session = WorkoutSession(db: db, editing: w.id, deleteOnCancel: true)
        session.addExercises(["push_up"])
        session.cancelEdits()
        XCTAssertNil(try db.workoutDetail(id: w.id))
        XCTAssertNil(try db.activeWorkout())
    }

    func testPastWorkoutSavedWithSets() throws {
        let w = try db.createPastWorkout(on: Date().addingTimeInterval(-2 * 86_400))
        let session = WorkoutSession(db: db, editing: w.id, deleteOnCancel: true)
        session.addExercises(["push_up"])
        var s = try XCTUnwrap(session.bundle?.exercises[0].sets[0])
        s.reps = 25
        session.updateSet(s)
        session.toggleSet(s.id)
        let b = try XCTUnwrap(session.bundle?.workout)
        XCTAssertTrue(session.finish(title: "Push-ups", notes: nil, start: b.startTime, end: try XCTUnwrap(b.endTime)))
        XCTAssertEqual(try db.calendarEntries().map(\.title), ["Push-ups"])
    }

    func testEmptyFinishedWorkoutsAreCleanedUp() throws {
        _ = try db.createPastWorkout(on: Date().addingTimeInterval(-86_400))
        try db.writer.write { db in try AppDatabase.deleteEmptyFinishedWorkouts(db) }
        XCTAssertTrue(try db.calendarEntries().isEmpty)
    }

    func testSummaryCountsOrdinalStreakAndMuscles() throws {
        try logWorkout(["barbell_back_squat"], daysAgo: 8)
        let id = try logWorkout(["barbell_bench_press"], kg: 110, daysAgo: 0)
        let summary = try XCTUnwrap(try db.workoutSummary(id: id))
        XCTAssertEqual(summary.ordinal, 2)
        XCTAssertGreaterThanOrEqual(summary.streakWeeks, 1)
        XCTAssertEqual(summary.muscles.first?.muscle, .chest)
        XCTAssertEqual(summary.muscles.first { $0.muscle == .triceps }?.sets, 0.5, "secondary muscles count half")
        XCTAssertEqual(summary.volumeKg, 550)
    }

    // MARK: Statistics and export

    func testStatsEntriesRespectThePeriod() throws {
        try logWorkout(["barbell_back_squat"], daysAgo: 60)
        try logWorkout(["barbell_back_squat", "barbell_bench_press"], daysAgo: 2)
        XCTAssertEqual(try db.statsEntries(since: nil).count, 3)
        let recent = try db.statsEntries(since: Date().addingTimeInterval(-30 * 86_400))
        XCTAssertEqual(recent.count, 2)
        XCTAssertEqual(recent.reduce(0) { $0 + $1.volumeKg }, 1000)
        XCTAssertTrue(recent.contains { $0.primary == .chest && $0.secondary.contains(.triceps) })
    }

    func testExportWritesOneLinePerSet() throws {
        try logWorkout(["barbell_back_squat", "barbell_bench_press"], daysAgo: 1)
        let url = try db.exportCSV(settings: .defaults)
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        XCTAssertEqual(lines.count, 3, "header + 2 sets")
        XCTAssertTrue(lines[0].hasPrefix("workout,start,end,exercise"))
        XCTAssertTrue(lines.contains { $0.contains("Barbell Bench Press") })
    }

    // MARK: Previous values and ordering

    func testPreviousValuesCanComeFromTheSameRoutine() throws {
        let bench = try XCTUnwrap(try db.exercise(id: "barbell_bench_press"))
        let routineA = try db.saveRoutine(RoutineDraft(title: "A", exercises: [.init(template: bench, sets: [.init()])]))
        let routineB = try db.saveRoutine(RoutineDraft(title: "B", exercises: [.init(template: bench, sets: [.init()])]))
        try logWorkout(["barbell_bench_press"], kg: 80, daysAgo: 3, routineId: routineA)
        try logWorkout(["barbell_bench_press"], kg: 100, daysAgo: 1, routineId: routineB)
        var s = try db.settings()
        s.previousValuesSource = .sameRoutine
        try db.saveSettings(s)
        _ = try db.startWorkout(fromRoutine: routineA)
        XCTAssertEqual(try XCTUnwrap(try db.activeWorkout()).exercises[0].previous.first?.weightKg, 80)
        s.previousValuesSource = .any
        try db.saveSettings(s)
        XCTAssertEqual(try XCTUnwrap(try db.activeWorkout()).exercises[0].previous.first?.weightKg, 100)
    }

    func testRoutinesAndFoldersReorder() throws {
        let squat = try XCTUnwrap(try db.exercise(id: "barbell_back_squat"))
        let one = try db.saveRoutine(RoutineDraft(title: "One", exercises: [.init(template: squat, sets: [.init()])]))
        _ = try db.saveRoutine(RoutineDraft(title: "Two", exercises: [.init(template: squat, sets: [.init()])]))
        try db.moveRoutine(id: one, by: 1)
        XCTAssertEqual(try db.routineSections().first?.routines.map(\.routine.title), ["Two", "One"])
        let a = try db.createFolder(title: "A")
        _ = try db.createFolder(title: "B")
        try db.moveFolder(id: a.id, by: 1)
        XCTAssertEqual(try db.folders().map(\.title), ["B", "A"])
    }
}
