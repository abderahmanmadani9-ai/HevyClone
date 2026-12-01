import XCTest
@testable import Liftlog

/// Daily streak, XP and levels, quests, rank history, rewards, record history and CSV formats.
final class GamificationTests: XCTestCase {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func day(_ d: Int, hour: Int = 10) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 1, day: d, hour: hour))!
    }

    // MARK: Streak

    func testDailyStreakToleratesThreeDaysOff() {
        let c = utc
        XCTAssertEqual(DailyStreak.current([], calendar: c, now: day(5)), 0)
        // Jan 1, 2 (same day twice counts once), then 3 full days off, then Jan 6.
        let dates = [day(1), day(2, hour: 8), day(2, hour: 18), day(6)]
        XCTAssertEqual(DailyStreak.current(dates, calendar: c, now: day(6)), 3)
        XCTAssertEqual(DailyStreak.current(dates, calendar: c, now: day(9)), 3, "2 full days off: still alive")
        XCTAssertEqual(DailyStreak.current(dates, calendar: c, now: day(10)), 3, "3 full days off: still alive")
        XCTAssertEqual(DailyStreak.current(dates, calendar: c, now: day(11)), 0, "4 full days off: reset")
        // 4 full days between Jan 6 and Jan 11 break the chain.
        XCTAssertEqual(DailyStreak.current(dates + [day(11)], calendar: c, now: day(11)), 1)
    }

    // MARK: XP and levels

    func testLevelsNeedMoreXPEachTime() {
        XCTAssertEqual(XPRules.threshold(level: 1), 500)
        XCTAssertEqual(XPRules.threshold(level: 2), 650)
        XCTAssertEqual(XPRules.threshold(level: 3), 800)
        XCTAssertEqual(XPRules.progress(totalXP: 0), LevelProgress(level: 1, xpIntoLevel: 0, xpForNext: 500, totalXP: 0))
        XCTAssertEqual(XPRules.progress(totalXP: 500).level, 2)
        XCTAssertEqual(XPRules.progress(totalXP: 1149), LevelProgress(level: 2, xpIntoLevel: 649, xpForNext: 650, totalXP: 1149))
        XCTAssertEqual(XPRules.progress(totalXP: 1150).level, 3)
        XCTAssertEqual(WorkoutXP(workingSets: 12, records: 2, rankUps: 1).total, 100 + 120 + 100 + 150)
    }

    func testQuestsShowProgress() {
        let daily = Quests.daily(ActivityStats(workouts: 1, workingSets: 8, records: 0, rankUps: 0, rankedExercises: 2))
        XCTAssertEqual(daily.map(\.isDone), [true, false, true])
        XCTAssertEqual(daily[1].fraction, 8.0 / 12, accuracy: 0.0001)
        let weekly = Quests.weekly(ActivityStats(workouts: 4, workingSets: 40, records: 1, rankUps: 0, rankedExercises: 3))
        XCTAssertEqual(weekly.map(\.isDone), [true, true, false])
    }

    // MARK: Rank history

    func testRankHistoryFindsRankUpsAndBuildsTheGSRCurve() {
        let samples = [
            RankedSetSample(workoutId: "w1", date: day(1), templateId: "barbell_bench_press", score: 312),   // Silver I
            RankedSetSample(workoutId: "w1", date: day(1), templateId: "barbell_bench_press", score: 305),
            RankedSetSample(workoutId: "w2", date: day(3), templateId: "barbell_bench_press", score: 350),   // Silver II
            RankedSetSample(workoutId: "w2", date: day(3), templateId: "barbell_back_squat", score: 500),   // first time: no rank-up
            RankedSetSample(workoutId: "w3", date: day(5), templateId: "barbell_bench_press", score: 360),   // still Silver II
        ]
        let r = RankHistory.run(samples, catalog: .shared)
        XCTAssertEqual(r.rankUps.count, 1)
        XCTAssertEqual(r.rankUps.first?.workoutId, "w2")
        XCTAssertEqual(r.rankUps.first?.from.title, "Silver I")
        XCTAssertEqual(r.rankUps.first?.to.title, "Silver II")
        XCTAssertEqual(r.gsr.map(\.workoutId), ["w1", "w2", "w3"])
        XCTAssertEqual(r.gsr[0].gsr, 312, accuracy: 0.001, "one muscle ranked: the GSR is its score")
        XCTAssertGreaterThan(r.gsr[1].gsr, r.gsr[0].gsr)
    }

    // MARK: Database

    @discardableResult
    private func log(_ db: AppDatabase, _ id: String, kg: Double, reps: Int, sets: Int, daysAgo: Double,
                     bodyweight: Double = 80) throws -> String {
        let start = Date().addingTimeInterval(-daysAgo * 86_400)
        let w = try db.startEmptyWorkout(at: start)
        try db.addExercises([id], to: w.id)
        let e = try XCTUnwrap(try db.activeWorkout()).exercises[0]
        for i in 0..<sets {
            var s: WorkoutSet
            if i < e.sets.count { s = e.sets[i] } else { s = try db.addSet(to: e.id) }
            s.weightKg = kg; s.reps = reps; s.completed = true
            try db.saveSet(s)
        }
        try db.finishWorkout(id: w.id, title: "W", notes: nil, start: start, end: start.addingTimeInterval(3600),
                             bodyweightKg: bodyweight)
        return w.id
    }

    func testProgressRewardAndRecordHistoryFromRealWorkouts() throws {
        let db = try AppDatabase.testDatabase()
        try log(db, "barbell_bench_press", kg: 60, reps: 5, sets: 3, daysAgo: 2)      // Silver I baseline
        let second = try log(db, "barbell_bench_press", kg: 100, reps: 5, sets: 2, daysAgo: 0)   // Diamond I

        let reward = try XCTUnwrap(try db.workoutReward(id: second, calendar: .current))
        XCTAssertEqual(reward.xp.workingSets, 2)
        XCTAssertEqual(reward.xp.rankUps, 1)
        XCTAssertEqual(reward.rankUps.first?.to.tier, .diamond)
        XCTAssertGreaterThanOrEqual(reward.xp.records, 3, "weight, 1RM and set volume")
        XCTAssertEqual(reward.levelAfter.totalXP - reward.levelBefore.totalXP, reward.xp.total)
        XCTAssertEqual(reward.streakDays, 2, "1 full day off keeps the streak")

        let progress = try db.playerProgress(calendar: .current)
        // First workout: 100 + 3 × 10; second: 100 + 2 × 10 + records × 50 + 150.
        XCTAssertEqual(progress.level.totalXP, 130 + reward.xp.total)
        XCTAssertEqual(progress.streakDays, 2)
        XCTAssertTrue(progress.dailyQuests.first { $0.id == "d-workout" }?.isDone ?? false)
        XCTAssertTrue(progress.weeklyQuests.first { $0.id == "w-rankup" }?.isDone ?? false)

        let history = try db.recordHistory()
        XCTAssertTrue(history.allSatisfy { $0.workoutId == second })
        XCTAssertTrue(history.contains { $0.kind == .best1RM })
    }

    func testHevyAndStrongExportsImportBack() throws {
        let source = try AppDatabase.testDatabase()
        try log(source, "barbell_bench_press", kg: 100, reps: 5, sets: 2, daysAgo: 1)
        for format in [CSVExportFormat.hevy, .strong] {
            let text = try String(contentsOf: try source.exportCSV(settings: .defaults, format: format), encoding: .utf8)
            let fresh = try AppDatabase.testDatabase()
            let summary = try fresh.importCSV(text)
            XCTAssertEqual(summary.workoutsImported, 1, "\(format)")
            XCTAssertEqual(summary.setsImported, 2, "\(format)")
            XCTAssertEqual(summary.exercisesCreated, 0, "\(format): matched by name")
            let card = try XCTUnwrap(try fresh.finishedWorkouts().first)
            XCTAssertEqual(card.volumeKg, 1000, accuracy: 0.1, "\(format)")
        }
    }

    func testStrongSetOrderLettersBecomeSetTypes() throws {
        let csv = """
        Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE
        2026-11-30 07:30:00,Push,1h 0m,Bench Press (Barbell),W,60,10,,,,,
        2026-11-30 07:30:00,Push,1h 0m,Bench Press (Barbell),1,100,5,,,,,8
        2026-11-30 07:30:00,Push,1h 0m,Bench Press (Barbell),D,80,8,,,,,
        """
        let db = try AppDatabase.testDatabase()
        try db.importCSV(csv)
        let w = try XCTUnwrap(try db.workoutDetail(id: try XCTUnwrap(try db.finishedWorkouts().first).id))
        XCTAssertEqual(w.exercises.first?.template.id, "barbell_bench_press")
        XCTAssertEqual(w.exercises.first?.sets.map(\.type), [.warmup, .normal, .dropset])
        XCTAssertEqual(w.exercises.first?.sets[1].rpe, 8)
    }

    func testHealthLogKeepsAllSeventeenMeasurements() throws {
        let db = try AppDatabase.testDatabase()
        var m = BodyMeasurement(date: "2026-11-30", weightKg: 80, fatPercent: 14)
        m.neckCm = 38; m.shoulderCm = 120; m.chestCm = 104; m.waistCm = 82; m.abdomenCm = 84; m.hipsCm = 98
        m.leftBicepCm = 37; m.rightBicepCm = 37.5; m.leftForearmCm = 30; m.rightForearmCm = 30.5
        m.leftThighCm = 58; m.rightThighCm = 58.5; m.leftCalfCm = 38; m.rightCalfCm = 38.5
        try db.saveMeasurement(m)
        let back = try XCTUnwrap(try db.measurements().first)
        XCTAssertEqual(back.rightCalfCm, 38.5)
        XCTAssertEqual(back.neckCm, 38)
        XCTAssertEqual(back.abdomenCm, 84)
        XCTAssertEqual(back.rightForearmCm, 30.5)
    }
}
