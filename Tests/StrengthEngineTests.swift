import XCTest
@testable import Liftlog

/// Ranked scoring rules. Expected values come from replica/tools/strength_reference.py.
final class StrengthEngineTests: XCTestCase {
    let catalog = StrengthCatalog.shared
    let bw = 80.0

    private func entry(_ id: String) throws -> StrengthCatalog.Entry {
        try XCTUnwrap(catalog.entry(id), "\(id) missing from the catalogue")
    }

    private func set(_ weight: Double?, _ reps: Int, type: SetType = .normal, rpe: Double? = nil, done: Bool = true) -> WorkoutSet {
        WorkoutSet(id: UUID().uuidString, workoutExerciseId: "e", position: 0, type: type, weightKg: weight, reps: reps,
                   rpe: rpe, completed: done)
    }

    // MARK: Catalogue

    func testCatalogueShipsFortyRankedExercisesWithValidStandards() throws {
        XCTAssertEqual(catalog.exercises.count, 40)
        XCTAssertEqual(catalog.scoreAnchors, StrengthEngine.defaultAnchors)
        for e in catalog.exercises {
            XCTAssertTrue(e.isRanked, e.id)
            XCTAssertEqual(e.ratiosMale.count, 9, e.id)
            XCTAssertEqual(e.ratiosMale, e.ratiosMale.sorted(), e.id)
            XCTAssertEqual(Set(e.ratiosMale).count, 9, "\(e.id): ratios strictly increasing")
            XCTAssertFalse(e.primaryMuscles.isEmpty, e.id)
        }
        // Every muscle of the body graph has at least one ranked exercise.
        XCTAssertEqual(Set(catalog.exercises.flatMap(\.primaryMuscles)), Set(RankMuscle.allCases))
        XCTAssertEqual(try entry("pull_up").exerciseType, .bodyweightAssistedReps)
        XCTAssertEqual(try entry("cable_fly").equipment.stored, .machine)
        XCTAssertEqual(try entry("barbell_overhead_press").legacyPrimary, .shoulders)
    }

    // MARK: A. Load

    func testEffectiveLoadPerInputMode() {
        XCTAssertEqual(StrengthEngine.effectiveLoad(weightKg: 100, profile: .total, bodyweightKg: bw), 100)
        XCTAssertEqual(StrengthEngine.effectiveLoad(weightKg: 16, profile: LoadProfile(mode: .perHand), bodyweightKg: bw), 32)
        XCTAssertEqual(StrengthEngine.effectiveLoad(weightKg: 30, profile: LoadProfile(mode: .unilateral), bodyweightKg: bw), 30)
        let dip = LoadProfile(mode: .bodyweightPlusAdded, bwMultiplier: 1)
        XCTAssertEqual(StrengthEngine.effectiveLoad(weightKg: 10, profile: dip, bodyweightKg: bw), 90)
        XCTAssertEqual(StrengthEngine.effectiveLoad(weightKg: nil, profile: dip, bodyweightKg: bw), 80, "no weight typed = body weight")
        XCTAssertEqual(StrengthEngine.effectiveLoad(weightKg: -20, profile: dip, bodyweightKg: bw), 60, "assisted")
        XCTAssertNil(StrengthEngine.effectiveLoad(weightKg: 10, profile: dip, bodyweightKg: nil), "body weight unknown")
    }

    // MARK: B. 1RM

    func testCappedEpleyWithRepsInReserve() throws {
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.e1RM(load: 100, reps: 5)), 116.667, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.e1RM(load: 100, reps: 1)), 103.333, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.e1RM(load: 140, reps: 3, rir: 1)), 158.667, accuracy: 0.001)
        XCTAssertEqual(StrengthEngine.e1RM(load: 100, reps: 40), 200, "reps capped at 30")
        XCTAssertEqual(StrengthEngine.e1RM(load: 100, reps: 25, rir: 10), 200, "reps + RIR capped at 30")
        XCTAssertNil(StrengthEngine.e1RM(load: 0, reps: 5))
        XCTAssertNil(StrengthEngine.e1RM(load: 100, reps: 0))
        XCTAssertEqual(StrengthEngine.rir(fromRPE: 8), 2)
        XCTAssertEqual(StrengthEngine.rir(fromRPE: nil), 0)
    }

    func testWarmupsAndUntickedSetsNeverCount() throws {
        XCTAssertNil(StrengthEngine.e1RM(of: set(100, 5, type: .warmup), profile: .total, bodyweightKg: bw))
        XCTAssertNil(StrengthEngine.e1RM(of: set(100, 5, done: false), profile: .total, bodyweightKg: bw))
        XCTAssertNotNil(StrengthEngine.e1RM(of: set(100, 5, type: .dropset), profile: .total, bodyweightKg: bw))
        XCTAssertNotNil(StrengthEngine.e1RM(of: set(100, 5, type: .failure), profile: .total, bodyweightKg: bw))
        // RPE 9 adds one rep in reserve.
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.e1RM(of: set(100, 5, rpe: 9), profile: .total, bodyweightKg: bw)),
                       120, accuracy: 0.001)
    }

    // MARK: C. Score

    func testScoreInterpolation() throws {
        let ratios = try entry("barbell_bench_press").ratiosMale   // 0.45 … 2.05
        XCTAssertEqual(StrengthEngine.score(ratio: 0, ratios: ratios), 0)
        XCTAssertEqual(StrengthEngine.score(ratio: -1, ratios: ratios), 0)
        XCTAssertEqual(StrengthEngine.score(ratio: 0.225, ratios: ratios), 50.5, accuracy: 0.001)
        for (i, r) in ratios.enumerated() {
            XCTAssertEqual(StrengthEngine.score(ratio: r, ratios: ratios), Double(i + 1) * 100, accuracy: 0.001)
        }
        XCTAssertEqual(StrengthEngine.score(ratio: 1.35, ratios: ratios), 550, accuracy: 0.001)
        XCTAssertEqual(StrengthEngine.score(ratio: 2.25, ratios: ratios), 1000, accuracy: 0.001, "no ceiling past 900")
    }

    func testReferenceLifts() throws {
        // (exercise, weight typed, reps, RIR) → score and rank, for an 80 kg lifter.
        let cases: [(String, Double, Int, Double, Double, String)] = [
            ("barbell_bench_press", 100, 5, 0, 604.17, "Diamond I · 12 LP"),
            ("barbell_back_squat", 140, 3, 1, 644.44, "Diamond II · 33 LP"),
            ("pull_up", 10, 8, 0, 469.44, "Gold III · 8 LP"),
            ("dumbbell_curl", 16, 10, 0, 433.33, "Gold II · 0 LP"),
            ("barbell_deadlift", 300, 1, 0, 1141.67, "Olympian · 241 LP"),
        ]
        for (id, weight, reps, rir, score, label) in cases {
            let sim = try XCTUnwrap(StrengthEngine.simulate(entry: try entry(id), weightKg: weight, reps: reps, rir: rir, bodyweightKg: bw))
            XCTAssertEqual(sim.score, score, accuracy: 0.01, id)
            XCTAssertEqual(sim.rank?.label, label, id)
        }
    }

    // MARK: D. Rank

    func testRankBoundaries() {
        XCTAssertNil(StrengthEngine.rank(score: 0))
        XCTAssertNil(StrengthEngine.rank(score: 0.5))
        XCTAssertEqual(StrengthEngine.rank(score: 1), Rank(tier: .wood, division: .one, lp: 0))
        XCTAssertEqual(StrengthEngine.rank(score: 50.5), Rank(tier: .wood, division: .one, lp: 75))
        XCTAssertEqual(StrengthEngine.rank(score: 67), Rank(tier: .wood, division: .two, lp: 0))
        XCTAssertEqual(StrengthEngine.rank(score: 100), Rank(tier: .wood, division: .two, lp: 49))
        XCTAssertEqual(StrengthEngine.rank(score: 134), Rank(tier: .wood, division: .three, lp: 0))
        XCTAssertEqual(StrengthEngine.rank(score: 199.9), Rank(tier: .wood, division: .three, lp: 99))
        XCTAssertEqual(StrengthEngine.rank(score: 200), Rank(tier: .bronze, division: .one, lp: 0))
        XCTAssertEqual(StrengthEngine.rank(score: 310), Rank(tier: .silver, division: .one, lp: 30))
        XCTAssertEqual(StrengthEngine.rank(score: 487), Rank(tier: .gold, division: .three, lp: 60))
        XCTAssertEqual(StrengthEngine.rank(score: 899.99), Rank(tier: .titan, division: .three, lp: 99))
        XCTAssertEqual(StrengthEngine.rank(score: 900), Rank(tier: .olympian, division: nil, lp: 0))
        XCTAssertEqual(StrengthEngine.rank(score: 1234.9), Rank(tier: .olympian, division: nil, lp: 334))
        XCTAssertEqual(StrengthEngine.rank(score: 487)?.label, "Gold III · 60 LP")
    }

    func testRankOrderIgnoresLP() throws {
        let goldIII = try XCTUnwrap(StrengthEngine.rank(score: 470))
        let goldIIIMore = try XCTUnwrap(StrengthEngine.rank(score: 499))
        let plat = try XCTUnwrap(StrengthEngine.rank(score: 500))
        XCTAssertFalse(goldIII < goldIIIMore, "same division")
        XCTAssertTrue(goldIIIMore < plat)
        XCTAssertTrue(try XCTUnwrap(StrengthEngine.rank(score: 899)) < Rank(tier: .olympian, division: nil, lp: 0))
    }

    func testNextDivisionTargetsAndInverseScore() throws {
        let bench = try entry("barbell_bench_press")
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.weightNeeded(for: 500, entry: bench, reps: 5, bodyweightKg: bw)),
                       85.714, accuracy: 0.001)
        let curl = try entry("dumbbell_curl")
        let perHand = try XCTUnwrap(StrengthEngine.weightNeeded(for: 433.333, entry: curl, reps: 10, bodyweightKg: bw))
        XCTAssertEqual(perHand, 16, accuracy: 0.01)
        let pull = try entry("pull_up")
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.weightNeeded(for: 400, entry: pull, reps: 1, bodyweightKg: bw)),
                       20.645, accuracy: 0.001, "added load on top of body weight")
        XCTAssertEqual(StrengthEngine.nextDivisionScore(after: Rank(tier: .gold, division: .three, lp: 5)), 500)
        XCTAssertEqual(StrengthEngine.nextDivisionScore(after: Rank(tier: .wood, division: .one, lp: 5)), 67)
        XCTAssertNil(StrengthEngine.nextDivisionScore(after: Rank(tier: .olympian, division: nil, lp: 5)))
        for s in [10.0, 150, 333, 650, 950] {
            let r = try XCTUnwrap(StrengthEngine.ratio(forScore: s, ratios: bench.ratiosMale))
            XCTAssertEqual(StrengthEngine.score(ratio: r, ratios: bench.ratiosMale), s, accuracy: 0.0001)
        }
    }

    // MARK: E. Muscles and GSR

    func testMuscleScore() throws {
        XCTAssertNil(StrengthEngine.muscleScore([]))
        XCTAssertEqual(StrengthEngine.muscleScore([500]), 500)
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.muscleScore([400, 600])), 500, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.muscleScore([600, 500, 100])), 505, accuracy: 0.0001)
    }

    func testMuscleScoresUsePrimaryMusclesOnly() {
        let scores = StrengthEngine.muscleScores(bestByExercise: ["barbell_deadlift": 500, "barbell_bench_press": 300,
                                                                  "close_grip_bench_press": 700, "not_ranked": 999],
                                                 catalog: catalog)
        XCTAssertEqual(scores[.lowerBack], 500)
        XCTAssertEqual(scores[.glutes], 500)
        XCTAssertEqual(scores[.hamstrings], 500)
        XCTAssertEqual(scores[.chest], 300, "close-grip bench works the chest only as a secondary muscle")
        XCTAssertEqual(scores[.triceps], 700)
        XCTAssertNil(scores[.quads], "nothing logged: unranked")
        XCTAssertEqual(scores.count, 5)
    }

    func testGlobalStrengthRating() throws {
        XCTAssertNil(StrengthEngine.gsr([]))
        XCTAssertEqual(StrengthEngine.gsr([420]), 420)
        // Odd count: the top half rounded up (2 of 3) weighs 1.3.
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.gsr([200, 600, 400])), 1440 / 3.3, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(StrengthEngine.gsr([800, 600, 400, 200])), 560, accuracy: 0.0001)
    }

    // MARK: F. Records with effective load

    func testRecordsUseEffectiveLoadAndBodyweightRepRecords() throws {
        let perHand = LoadProfile(mode: .perHand)
        let curl = RecordEngine.setValues(set(16, 10), type: .weightReps, profile: perHand)
        XCTAssertEqual(curl[RecordKey(kind: .heaviestWeight)], 16, "weight record = weight typed")
        XCTAssertEqual(curl[RecordKey(kind: .bestSetVolume)], 320, "volume = load × reps")
        XCTAssertEqual(try XCTUnwrap(curl[RecordKey(kind: .best1RM)]), 42.667, accuracy: 0.001)

        let pull = LoadProfile(mode: .bodyweightPlusAdded, bwMultiplier: 1)
        let bodyOnly = RecordEngine.setValues(set(nil, 12), type: .bodyweightAssistedReps, profile: pull, bodyweightKg: bw)
        XCTAssertEqual(bodyOnly[RecordKey(kind: .mostReps)], 12)
        XCTAssertNil(bodyOnly[RecordKey(kind: .heaviestWeight)])
        XCTAssertEqual(try XCTUnwrap(bodyOnly[RecordKey(kind: .best1RM)]), 112, accuracy: 0.001)
        let weighted = RecordEngine.setValues(set(10, 8), type: .bodyweightAssistedReps, profile: pull, bodyweightKg: bw)
        XCTAssertNil(weighted[RecordKey(kind: .mostReps)], "reps record only at body weight")
        XCTAssertEqual(weighted[RecordKey(kind: .heaviestWeight)], 10)
        XCTAssertEqual(weighted[RecordKey(kind: .bestSetVolume)], 720)
        let unknownBodyweight = RecordEngine.setValues(set(10, 8), type: .bodyweightAssistedReps, profile: pull)
        XCTAssertNil(unknownBodyweight[RecordKey(kind: .best1RM)])
    }

    func testLiveRecordForAddedLoad() {
        let pull = LoadProfile(mode: .bodyweightPlusAdded, bwMultiplier: 1)
        let session = RecordEngine.Session(workoutId: "w1", date: Date(timeIntervalSince1970: 0),
                                           sets: [set(5, 8)], bodyweightKg: bw)
        let bests = RecordEngine.run([session], type: .bodyweightAssistedReps, profile: pull).bests
        let kinds = RecordEngine.liveRecords(for: set(10, 8), type: .bodyweightAssistedReps, profile: pull, bodyweightKg: bw,
                                             historyBests: bests, earlierToday: [])
        XCTAssertEqual(Set(kinds), [.heaviestWeight, .best1RM, .bestSetVolume])
    }
}
