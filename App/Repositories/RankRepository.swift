import Foundation
import GRDB

// Ranks screen (Your Rank, Calculator) and live rank-ups. Scores come from StrengthEngine;
// each set is scored with the body weight of its own workout.

/// The best score ever logged on one ranked exercise.
struct ExerciseRankSummary: Identifiable, Hashable {
    let templateId: String
    let title: String
    let entry: StrengthCatalog.Entry
    let bestScore: Double
    let bestE1RM: Double
    let achievedAt: Date

    var id: String { templateId }
    var rank: Rank? { StrengthEngine.rank(score: bestScore) }
}

struct RankOverview: Hashable {
    /// Best first.
    var exercises: [ExerciseRankSummary]
    /// Ranked muscles only; a muscle missing here is unranked.
    var muscleScores: [RankMuscle: Double]
    var gsr: Double?
    var currentBodyweightKg: Double?

    var gsrRank: Rank? { gsr.flatMap { StrengthEngine.rank(score: $0) } }

    static let empty = RankOverview(exercises: [], muscleScores: [:], gsr: nil, currentBodyweightKg: nil)
}

extension AppDatabase {
    struct RankedBest: Hashable {
        var score: Double
        var e1RM: Double
        var date: Date
    }

    /// Best score per ranked exercise over finished workouts (working sets only).
    static func rankedBests(_ db: Database, catalog: StrengthCatalog = .shared,
                            excludingWorkout: String? = nil, templateId: String? = nil) throws -> [String: RankedBest] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT s.*, e.exercise_template_id AS t_id, w.start_time AS w_start,
                   \(workoutBodyweightSQL) AS w_bodyweight
            FROM workout_set s
            JOIN workout_exercise e ON e.id = s.workout_exercise_id
            JOIN workout w ON w.id = e.workout_id
            JOIN exercise_template t ON t.id = e.exercise_template_id
            WHERE t.is_ranked = 1 AND w.is_in_progress = 0 AND s.completed = 1 AND s.type != 'warmup'
              AND w.id != ? AND (? IS NULL OR t.id = ?)
            """, arguments: [excludingWorkout ?? "", templateId, templateId])
        var best: [String: RankedBest] = [:]
        for row in rows {
            let id: String = row["t_id"]
            guard let entry = catalog.entry(id) else { continue }
            let set = try WorkoutSet(row: row)
            let bodyweight: Double? = row["w_bodyweight"]
            guard let bw = bodyweight,
                  let score = StrengthEngine.score(of: set, entry: entry, bodyweightKg: bw),
                  let orm = StrengthEngine.e1RM(of: set, profile: entry.profile, bodyweightKg: bw) else { continue }
            if score > (best[id]?.score ?? 0) {
                best[id] = RankedBest(score: score, e1RM: orm, date: row["w_start"])
            }
        }
        return best
    }

    func rankOverview(catalog: StrengthCatalog = .shared) throws -> RankOverview {
        try writer.read { db in
            let bests = try Self.rankedBests(db, catalog: catalog)
            let titles = Dictionary(uniqueKeysWithValues: try Row.fetchAll(db, sql: "SELECT id, title FROM exercise_template WHERE is_ranked = 1")
                .map { (row: Row) -> (String, String) in (row["id"], row["title"]) })
            let exercises = bests.compactMap { id, b -> ExerciseRankSummary? in
                guard let entry = catalog.entry(id) else { return nil }
                return ExerciseRankSummary(templateId: id, title: titles[id] ?? entry.name, entry: entry,
                                           bestScore: b.score, bestE1RM: b.e1RM, achievedAt: b.date)
            }
            .sorted { $0.bestScore > $1.bestScore }
            let muscles = StrengthEngine.muscleScores(bestByExercise: bests.mapValues(\.score), catalog: catalog)
            let bodyweight = try Double.fetchOne(db, sql: """
                SELECT weight_kg FROM body_measurement WHERE weight_kg IS NOT NULL ORDER BY date DESC LIMIT 1
                """)
            return RankOverview(exercises: exercises, muscleScores: muscles,
                                gsr: StrengthEngine.gsr(Array(muscles.values)), currentBodyweightKg: bodyweight)
        }
    }

    /// Best score of one exercise in finished workouts other than `excludingWorkout` (what a live set has to beat).
    func bestRankScore(templateId: String, excludingWorkout: String?) throws -> Double? {
        try writer.read { db in
            try Self.rankedBests(db, excludingWorkout: excludingWorkout, templateId: templateId)[templateId]?.score
        }
    }
}
