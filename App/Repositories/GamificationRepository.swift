import Foundation
import GRDB

// Level, XP, daily streak, quests, rank history and the reward of one workout.
// Everything is computed from history, so editing or deleting a workout updates it.

struct PlayerProgress: Hashable {
    var level: LevelProgress
    var streakDays: Int
    var dailyQuests: [Quest]
    var weeklyQuests: [Quest]

    static let empty = PlayerProgress(level: .start, streakDays: 0,
                                      dailyQuests: Quests.daily(ActivityStats()), weeklyQuests: Quests.weekly(ActivityStats()))
}

/// What one saved workout earned (the celebration on the summary screen).
struct WorkoutReward: Hashable {
    struct RankUpLine: Hashable, Identifiable {
        let templateId: String
        let title: String
        let from: Rank
        let to: Rank
        var id: String { templateId }
    }

    var xp: WorkoutXP
    var rankUps: [RankUpLine]
    var levelBefore: LevelProgress
    var levelAfter: LevelProgress
    var streakDays: Int

    var leveledUp: Bool { levelAfter.level > levelBefore.level }
}

extension AppDatabase {
    /// Records that count for XP and quests: the four kinds of the ranked module.
    static let rewardedRecordKinds: [RecordKind] = [.heaviestWeight, .best1RM, .bestSetVolume, .mostReps]

    struct WorkoutActivity: Hashable {
        var id: String
        var start: Date
        var workingSets: Int
        var records: Int
        var rankedExercises: Int
    }

    /// Scores of every working set of a ranked exercise in finished workouts.
    static func rankedSamples(_ db: Database, catalog: StrengthCatalog = .shared) throws -> [RankedSetSample] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT s.*, e.exercise_template_id AS t_id, w.id AS w_id, w.start_time AS w_start,
                   \(workoutBodyweightSQL) AS w_bodyweight
            FROM workout_set s
            JOIN workout_exercise e ON e.id = s.workout_exercise_id
            JOIN workout w ON w.id = e.workout_id
            JOIN exercise_template t ON t.id = e.exercise_template_id
            WHERE t.is_ranked = 1 AND w.is_in_progress = 0 AND s.completed = 1 AND s.type != 'warmup'
            """)
        var out: [RankedSetSample] = []
        for row in rows {
            let id: String = row["t_id"]
            guard let entry = catalog.entry(id) else { continue }
            let set = try WorkoutSet(row: row)
            let bodyweight: Double? = row["w_bodyweight"]
            guard let score = StrengthEngine.score(of: set, entry: entry, bodyweightKg: bodyweight) else { continue }
            out.append(RankedSetSample(workoutId: row["w_id"], date: row["w_start"], templateId: id, score: score))
        }
        return out
    }

    static func workoutActivities(_ db: Database) throws -> [WorkoutActivity] {
        let kinds = rewardedRecordKinds.map { "'\($0.rawValue)'" }.joined(separator: ",")
        return try Row.fetchAll(db, sql: """
            SELECT w.id, w.start_time,
              (SELECT COUNT(*) FROM workout_set s JOIN workout_exercise e ON e.id = s.workout_exercise_id
                 WHERE e.workout_id = w.id AND s.completed = 1 AND s.type != 'warmup') AS sets,
              (SELECT COUNT(*) FROM personal_record p WHERE p.workout_id = w.id AND p.kind IN (\(kinds))) AS records,
              (SELECT COUNT(DISTINCT e.exercise_template_id) FROM workout_exercise e
                 JOIN exercise_template t ON t.id = e.exercise_template_id
                 WHERE e.workout_id = w.id AND t.is_ranked = 1) AS ranked
            FROM workout w
            WHERE w.is_in_progress = 0
            ORDER BY w.start_time
            """).map { row in
            WorkoutActivity(id: row["id"], start: row["start_time"], workingSets: row["sets"],
                            records: row["records"], rankedExercises: row["ranked"])
        }
    }

    func rankHistory(catalog: StrengthCatalog = .shared) throws -> RankHistory.Result {
        try writer.read { db in RankHistory.run(try Self.rankedSamples(db, catalog: catalog), catalog: catalog) }
    }

    private static func xp(of a: WorkoutActivity, rankUps: [String: Int]) -> WorkoutXP {
        WorkoutXP(workingSets: a.workingSets, records: a.records, rankUps: rankUps[a.id] ?? 0)
    }

    func playerProgress(calendar: Calendar, now: Date = Date()) throws -> PlayerProgress {
        try writer.read { db in
            let activities = try Self.workoutActivities(db)
            let history = RankHistory.run(try Self.rankedSamples(db), catalog: .shared)
            let rankUps = Dictionary(grouping: history.rankUps, by: \.workoutId).mapValues(\.count)
            let total = activities.reduce(0) { $0 + Self.xp(of: $1, rankUps: rankUps).total }
            func stats(_ list: [WorkoutActivity]) -> ActivityStats {
                ActivityStats(workouts: list.count,
                              workingSets: list.reduce(0) { $0 + $1.workingSets },
                              records: list.reduce(0) { $0 + $1.records },
                              rankUps: list.reduce(0) { $0 + (rankUps[$1.id] ?? 0) },
                              rankedExercises: list.reduce(0) { $0 + $1.rankedExercises })
            }
            let today = activities.filter { calendar.isDate($0.start, inSameDayAs: now) }
            let week = calendar.dateInterval(of: .weekOfYear, for: now)
            let thisWeek = activities.filter { week?.contains($0.start) ?? false }
            return PlayerProgress(level: XPRules.progress(totalXP: total),
                                  streakDays: DailyStreak.current(activities.map(\.start), calendar: calendar, now: now),
                                  dailyQuests: Quests.daily(stats(today)),
                                  weeklyQuests: Quests.weekly(stats(thisWeek)))
        }
    }

    /// XP, rank-ups and level change of one finished workout (later workouts are left out).
    func workoutReward(id: String, calendar: Calendar) throws -> WorkoutReward? {
        try writer.read { db in
            let activities = try Self.workoutActivities(db)
            guard let index = activities.firstIndex(where: { $0.id == id }) else { return nil }
            let history = RankHistory.run(try Self.rankedSamples(db), catalog: .shared)
            let rankUps = Dictionary(grouping: history.rankUps, by: \.workoutId).mapValues(\.count)
            let upTo = activities[...index]
            let after = upTo.reduce(0) { $0 + Self.xp(of: $1, rankUps: rankUps).total }
            let earned = Self.xp(of: activities[index], rankUps: rankUps)
            let titles = Dictionary(uniqueKeysWithValues: try Row.fetchAll(db, sql: "SELECT id, title FROM exercise_template")
                .map { (row: Row) -> (String, String) in (row["id"], row["title"]) })
            let lines = history.rankUps.filter { $0.workoutId == id }.map {
                WorkoutReward.RankUpLine(templateId: $0.templateId, title: titles[$0.templateId] ?? $0.templateId, from: $0.from, to: $0.to)
            }
            return WorkoutReward(xp: earned, rankUps: lines,
                                 levelBefore: XPRules.progress(totalXP: after - earned.total),
                                 levelAfter: XPRules.progress(totalXP: after),
                                 streakDays: DailyStreak.current(upTo.map(\.start), calendar: calendar,
                                                                 now: activities[index].start))
        }
    }

    /// Every record of the four rewarded kinds, newest first (History › Records).
    func recordHistory(limit: Int = 300) throws -> [RecordHistoryLine] {
        try writer.read { db in
            let kinds = Self.rewardedRecordKinds.map { "'\($0.rawValue)'" }.joined(separator: ",")
            return try Row.fetchAll(db, sql: """
                SELECT p.id, p.kind, p.value, p.achieved_at, p.workout_id, t.id AS t_id, t.title
                FROM personal_record p JOIN exercise_template t ON t.id = p.exercise_template_id
                WHERE p.kind IN (\(kinds))
                ORDER BY p.achieved_at DESC
                LIMIT ?
                """, arguments: [limit]).map { row in
                RecordHistoryLine(id: row["id"], templateId: row["t_id"], exercise: row["title"], kind: row["kind"],
                                  value: row["value"], date: row["achieved_at"], workoutId: row["workout_id"])
            }
        }
    }
}

struct RecordHistoryLine: Identifiable, Hashable {
    let id: String
    let templateId: String
    let exercise: String
    let kind: RecordKind
    let value: Double
    let date: Date
    let workoutId: String
}
