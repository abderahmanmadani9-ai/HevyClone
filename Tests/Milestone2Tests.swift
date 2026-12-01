import XCTest
@testable import Liftlog

/// Records, routines, custom exercises, library sync and editing past workouts.
final class Milestone2Tests: XCTestCase {
    var db: AppDatabase!

    override func setUpWithError() throws {
        db = try AppDatabase.testDatabase()
    }

    // MARK: Helpers

    private func set(_ id: String, _ kg: Double, _ reps: Int, type: SetType = .normal) -> WorkoutSet {
        WorkoutSet(id: id, workoutExerciseId: "e", position: 0, type: type, weightKg: kg, reps: reps, completed: true)
    }

    /// Logs a finished workout with one exercise and the given (kg, reps) sets.
    @discardableResult
    private func logWorkout(_ template: String, _ sets: [(Double, Int)], daysAgo: Double) throws -> String {
        let start = Date().addingTimeInterval(-daysAgo * 86_400)
        let w = try db.startEmptyWorkout(at: start)
        try db.addExercises([template], to: w.id)
        let ex = try XCTUnwrap(try db.activeWorkout()).exercises[0]
        for (i, (kg, reps)) in sets.enumerated() {
            var s: WorkoutSet
            if i < ex.sets.count { s = ex.sets[i] } else { s = try db.addSet(to: ex.id) }
            s.type = .normal
            s.weightKg = kg; s.reps = reps; s.completed = true
            try db.saveSet(s)
        }
        try db.finishWorkout(id: w.id, title: "W", notes: nil, start: start, end: start.addingTimeInterval(3600))
        return w.id
    }

    // MARK: Record engine (pure)

    func testFirstSessionIsABaselineNotARecord() {
        let s1 = RecordEngine.Session(workoutId: "w1", date: Date(timeIntervalSince1970: 0), sets: [set("a", 100, 5)])
        let s2 = RecordEngine.Session(workoutId: "w2", date: Date(timeIntervalSince1970: 100), sets: [set("b", 105, 5)])
        let s3 = RecordEngine.Session(workoutId: "w3", date: Date(timeIntervalSince1970: 200),
                                      sets: [set("c", 200, 5, type: .warmup), set("d", 90, 5)])
        let result = RecordEngine.run([s3, s1, s2], type: .weightReps)
        XCTAssertTrue(result.events.allSatisfy { $0.workoutId == "w2" }, "only w2 beats the baseline; w3 is a warm-up and lighter")
        XCTAssertTrue(result.events.contains { $0.key.kind == .heaviestWeight && $0.value == 105 })
        XCTAssertEqual(result.bests[RecordKey(kind: .heaviestWeight)]?.value, 105)
    }

    func testRepMaxAtANewRepCountIsNotARecord() {
        let s1 = RecordEngine.Session(workoutId: "w1", date: Date(timeIntervalSince1970: 0), sets: [set("a", 100, 5)])
        let s2 = RecordEngine.Session(workoutId: "w2", date: Date(timeIntervalSince1970: 100), sets: [set("b", 60, 12)])
        let result = RecordEngine.run([s1, s2], type: .weightReps)
        XCTAssertFalse(result.events.contains { $0.key.kind == .repMax })
        XCTAssertEqual(result.bests[RecordKey(kind: .repMax, reps: 12)]?.value, 60)
    }

    func testLiveRecordsCompareWithHistoryAndEarlierSets() {
        let history = RecordEngine.run([RecordEngine.Session(workoutId: "w1", date: Date(), sets: [set("a", 100, 5)])],
                                       type: .weightReps).bests
        let heavier = set("x", 102.5, 5)
        XCTAssertTrue(RecordEngine.liveRecords(for: heavier, type: .weightReps, historyBests: history, earlierToday: [])
            .contains(.heaviestWeight))
        XCTAssertTrue(RecordEngine.liveRecords(for: heavier, type: .weightReps, historyBests: history,
                                               earlierToday: [set("y", 105, 5)]).isEmpty, "an earlier set today was heavier")
        XCTAssertTrue(RecordEngine.liveRecords(for: heavier, type: .weightReps, historyBests: [:], earlierToday: []).isEmpty,
                      "no history: nothing to beat yet")
    }

    // MARK: Stored records

    func testRecordsAreStoredAndRecalculatedOnDelete() throws {
        try logWorkout("barbell_bench_press", [(100, 5)], daysAgo: 3)
        let second = try logWorkout("barbell_bench_press", [(110, 5)], daysAgo: 1)
        XCTAssertGreaterThan(try db.records(forWorkout: second).count, 0)
        XCTAssertEqual(try db.finishedWorkouts().first?.recordCount, try db.records(forWorkout: second).count)
        let stats = try XCTUnwrap(try db.exerciseStats(templateId: "barbell_bench_press"))
        XCTAssertEqual(stats.bests[RecordKey(kind: .heaviestWeight)]?.value, 110)
        try db.deleteWorkout(id: second)
        let after = try XCTUnwrap(try db.exerciseStats(templateId: "barbell_bench_press"))
        XCTAssertEqual(after.bests[RecordKey(kind: .heaviestWeight)]?.value, 100)
        XCTAssertTrue(after.events.isEmpty)
    }

    // MARK: Library

    func testFrenchAliasesAndMovementFirstNames() throws {
        XCTAssertTrue(try db.exercises(matching: "développé couché").contains { $0.id == "barbell_bench_press" })
        XCTAssertTrue(try db.exercises(matching: "bench press barbell").contains { $0.id == "barbell_bench_press" })
        XCTAssertEqual(try db.exercise(id: "barbell_bench_press")?.title, "Barbell Bench Press")
        XCTAssertTrue(try db.exercises(matching: "souleve de terre").contains { $0.id == "barbell_deadlift" })
        XCTAssertTrue(try db.exercises(matching: "squat (barbell)").contains { $0.id == "barbell_back_squat" }, "old title still finds it")
        XCTAssertNil(try db.exercise(id: "arnold_press"), "removed from the library")
    }

    func testRetiredBuiltInExercisesBecomeCustomWhenUsedAndAreDeletedOtherwise() throws {
        try db.writer.write { db in
            let now = Date()
            for id in ["retired_used", "retired_unused"] {
                try ExerciseTemplate(id: id, title: id, type: .weightReps, primaryMuscle: .chest, equipment: .barbell,
                                     isCustom: false, instructions: nil, pinnedNote: nil, restSeconds: nil, archivedAt: nil,
                                     searchKey: id, createdAt: now, updatedAt: now).insert(db)
            }
        }
        try logWorkout("retired_used", [(50, 5)], daysAgo: 1)
        try db.writer.write { db in try Seed.sync(db) }
        let kept = try XCTUnwrap(try db.exercise(id: "retired_used"))
        XCTAssertTrue(kept.isCustom, "kept for history as your own exercise")
        XCTAssertFalse(kept.isRanked)
        XCTAssertNil(kept.archivedAt, "still in the library")
        XCTAssertNil(try db.exercise(id: "retired_unused"))
        XCTAssertEqual(try db.finishedWorkouts().first?.exerciseNames, ["retired_used"])
    }

    func testCustomExercises() throws {
        let created = try db.saveCustomExercise(CustomExerciseDraft(title: "Landmine Row", type: .weightReps,
                                                                     primaryMuscle: .upperBack, secondary: [.lats], equipment: .barbell))
        XCTAssertTrue(created.isCustom)
        XCTAssertTrue(try db.exercises(matching: "landmine row").contains { $0.id == created.id })
        XCTAssertTrue(try db.exercises(muscle: .lats).contains { $0.id == created.id })
        XCTAssertThrowsError(try db.saveCustomExercise(CustomExerciseDraft(title: "landmine row"))) { error in
            XCTAssertEqual(error.localizedDescription, CustomExerciseError.duplicateName.localizedDescription)
        }
        try logWorkout(created.id, [(40, 10)], daysAgo: 1)
        try db.deleteCustomExercise(id: created.id)
        XCTAssertNotNil(try db.exercise(id: created.id)?.archivedAt, "used, so archived rather than deleted")
    }

    // MARK: Routines

    func testRoutineRoundTripAndStart() throws {
        let bench = try XCTUnwrap(try db.exercise(id: "barbell_bench_press"))
        let row = try XCTUnwrap(try db.exercise(id: "barbell_row"))
        let folder = try db.createFolder(title: "Upper")
        var draft = RoutineDraft(title: "Push day", folderId: folder.id)
        draft.exercises = [
            RoutineDraft.Exercise(template: bench, restSeconds: 120,
                                  sets: [RoutineDraft.Set(type: .warmup, weightKg: 40, reps: 10),
                                         RoutineDraft.Set(weightKg: 80, reps: 5)]),
            RoutineDraft.Exercise(template: row, restSeconds: nil, usesRepRange: true,
                                  sets: [RoutineDraft.Set(weightKg: 60, repLow: 8, repHigh: 12)]),
        ]
        let id = try db.saveRoutine(draft)

        let loaded = try XCTUnwrap(try db.routineDraft(id: id))
        XCTAssertEqual(loaded.exercises.map(\.template.id), ["barbell_bench_press", "barbell_row"])
        XCTAssertTrue(loaded.exercises[1].usesRepRange)
        XCTAssertEqual(loaded.exercises[1].sets[0].repHigh, 12)
        let sections = try db.routineSections()
        XCTAssertEqual(sections.first { $0.folder?.id == folder.id }?.routines.map(\.routine.title), ["Push day"])

        let w = try db.startWorkout(fromRoutine: id)
        XCTAssertEqual(w.routineId, id)
        let active = try XCTUnwrap(try db.activeWorkout())
        XCTAssertEqual(active.exercises[0].item.restSeconds, 120)
        XCTAssertEqual(active.exercises[0].sets.map(\.type), [.warmup, .normal])
        XCTAssertEqual(active.exercises[0].sets[1].weightKg, 80)
        XCTAssertNil(active.exercises[1].sets[0].reps, "a rep range leaves reps to fill in")

        // Tick everything as planned: no change from the routine.
        for e in active.exercises {
            for var s in e.sets {
                if s.reps == nil { s.reps = 10 }
                s.completed = true
                try db.saveSet(s)
            }
        }
        let ticked = try XCTUnwrap(try db.activeWorkout())
        XCTAssertFalse(try db.workoutDiffersFromRoutine(ticked))
        _ = try db.addSet(to: ticked.exercises[0].id)
        var extra = try XCTUnwrap(try db.activeWorkout()).exercises[0].sets[2]
        extra.weightKg = 85; extra.reps = 3; extra.completed = true
        try db.saveSet(extra)
        XCTAssertTrue(try db.workoutDiffersFromRoutine(try XCTUnwrap(try db.activeWorkout())))

        try db.finishWorkout(id: w.id, title: "", notes: nil, start: w.startTime, end: Date())
        try db.updateRoutine(fromWorkout: w.id)
        let updated = try XCTUnwrap(try db.routineDraft(id: id))
        XCTAssertEqual(updated.exercises[0].sets.count, 3)
        XCTAssertTrue(updated.exercises[1].usesRepRange, "the rep range is kept")
    }

    func testDeletingAFolderKeepsItsRoutines() throws {
        let folder = try db.createFolder(title: "Legs")
        let squat = try XCTUnwrap(try db.exercise(id: "barbell_back_squat"))
        let id = try db.saveRoutine(RoutineDraft(title: "Leg day", folderId: folder.id,
                                                  exercises: [RoutineDraft.Exercise(template: squat, sets: [RoutineDraft.Set()])]))
        try db.deleteFolder(id: folder.id)
        XCTAssertNil(try db.routineDraft(id: id)?.folderId)
    }

    // MARK: Editing a finished workout

    func testEditingThenCancellingRestoresTheWorkout() throws {
        let id = try logWorkout("barbell_deadlift", [(140, 5), (150, 3)], daysAgo: 1)
        let session = WorkoutSession(db: db, editing: id)
        XCTAssertTrue(session.isEditing)
        var first = try XCTUnwrap(session.bundle?.exercises[0].sets[0])
        first.weightKg = 300
        session.updateSet(first)
        session.addExercises(["plank"])
        XCTAssertEqual(try db.workoutDetail(id: id)?.exercises.count, 2, "edits are written as you go")
        session.cancelEdits()
        let restored = try XCTUnwrap(try db.workoutDetail(id: id))
        XCTAssertEqual(restored.exercises.count, 1)
        XCTAssertEqual(restored.exercises[0].sets.map(\.weightKg), [140, 150])
    }

    func testEditingThenSavingRecomputesRecords() throws {
        try logWorkout("barbell_deadlift", [(140, 5)], daysAgo: 3)
        let id = try logWorkout("barbell_deadlift", [(150, 5)], daysAgo: 1)
        XCTAssertFalse(try db.records(forWorkout: id).isEmpty)
        let session = WorkoutSession(db: db, editing: id)
        var s = try XCTUnwrap(session.bundle?.exercises[0].sets[0])
        s.weightKg = 130
        session.updateSet(s)
        let w = try XCTUnwrap(session.bundle?.workout)
        XCTAssertTrue(session.finish(title: w.title, notes: nil, start: w.startTime, end: try XCTUnwrap(w.endTime)))
        XCTAssertTrue(try db.records(forWorkout: id).isEmpty, "130 kg no longer beats 140 kg")
        XCTAssertNil(try db.activeWorkout(), "editing never creates a running workout")
    }
}
