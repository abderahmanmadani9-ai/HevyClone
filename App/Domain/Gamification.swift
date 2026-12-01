import Foundation

// Solo gamification: daily streak, XP and levels, quests, and the rank history (rank-ups and
// GSR over time). Pure logic, no database. Rules: replica/ranked-phase1.md (Phase 2).

/// +1 per calendar day with a finished workout (at most one per day). The streak survives up to
/// 3 full calendar days without training and resets after more than that.
enum DailyStreak {
    static let toleranceDays = 3

    /// Full calendar days strictly between two days (same day = -1, next day = 0).
    static func fullDaysBetween(_ a: Date, _ b: Date, calendar: Calendar) -> Int {
        let from = calendar.startOfDay(for: a), to = calendar.startOfDay(for: b)
        return (calendar.dateComponents([.day], from: from, to: to).day ?? 0) - 1
    }

    static func current(_ dates: [Date], calendar: Calendar, now: Date = Date()) -> Int {
        let days = Set(dates.map { calendar.startOfDay(for: $0) }).sorted()
        guard let last = days.last else { return 0 }
        if fullDaysBetween(last, now, calendar: calendar) > toleranceDays { return 0 }
        var streak = 1
        var i = days.count - 1
        while i > 0, fullDaysBetween(days[i - 1], days[i], calendar: calendar) <= toleranceDays {
            streak += 1
            i -= 1
        }
        return streak
    }
}

/// 100 XP per finished workout, 10 per working set, 50 per record, 150 per rank-up.
/// Going from level L to L + 1 takes 500 + (L − 1) × 150 XP.
enum XPRules {
    static let perWorkout = 100
    static let perWorkingSet = 10
    static let perRecord = 50
    static let perRankUp = 150

    static func threshold(level: Int) -> Int { 500 + (max(1, level) - 1) * 150 }

    static func progress(totalXP: Int) -> LevelProgress {
        var level = 1
        var left = max(0, totalXP)
        while left >= threshold(level: level) {
            left -= threshold(level: level)
            level += 1
        }
        return LevelProgress(level: level, xpIntoLevel: left, xpForNext: threshold(level: level), totalXP: max(0, totalXP))
    }
}

struct LevelProgress: Hashable {
    var level: Int
    var xpIntoLevel: Int
    var xpForNext: Int
    var totalXP: Int

    var fraction: Double { xpForNext > 0 ? Double(xpIntoLevel) / Double(xpForNext) : 0 }

    static let start = LevelProgress(level: 1, xpIntoLevel: 0, xpForNext: XPRules.threshold(level: 1), totalXP: 0)
}

/// XP earned by one workout.
struct WorkoutXP: Hashable {
    var workingSets: Int
    var records: Int
    var rankUps: Int

    var total: Int {
        XPRules.perWorkout + workingSets * XPRules.perWorkingSet + records * XPRules.perRecord + rankUps * XPRules.perRankUp
    }
}

/// What a period's quests are measured on.
struct ActivityStats: Hashable {
    var workouts = 0
    var workingSets = 0
    var records = 0
    var rankUps = 0
    var rankedExercises = 0
}

struct Quest: Identifiable, Hashable {
    enum Period: Hashable { case daily, weekly }

    let id: String
    let period: Period
    let title: String
    let progress: Int
    let goal: Int

    var isDone: Bool { progress >= goal }
    var fraction: Double { goal > 0 ? min(1, Double(progress) / Double(goal)) : 0 }
}

/// Solo quests: three for today, three for this week. Nothing to unlock; they only show progress.
enum Quests {
    static func daily(_ s: ActivityStats) -> [Quest] {
        [
            Quest(id: "d-workout", period: .daily, title: String(localized: "Finish a workout"), progress: s.workouts, goal: 1),
            Quest(id: "d-sets", period: .daily, title: String(localized: "Log 12 working sets"), progress: s.workingSets, goal: 12),
            Quest(id: "d-ranked", period: .daily, title: String(localized: "Train a ranked exercise"), progress: s.rankedExercises, goal: 1),
        ]
    }

    static func weekly(_ s: ActivityStats) -> [Quest] {
        [
            Quest(id: "w-workouts", period: .weekly, title: String(localized: "Train 3 times"), progress: s.workouts, goal: 3),
            Quest(id: "w-record", period: .weekly, title: String(localized: "Set a personal record"), progress: s.records, goal: 1),
            Quest(id: "w-rankup", period: .weekly, title: String(localized: "Rank up an exercise"), progress: s.rankUps, goal: 1),
        ]
    }
}

// MARK: - Rank history

/// The score of one working set of a ranked exercise, in a finished workout.
struct RankedSetSample: Hashable {
    var workoutId: String
    var date: Date
    var templateId: String
    var score: Double
}

enum RankHistory {
    struct RankUp: Hashable, Identifiable {
        var workoutId: String
        var templateId: String
        var date: Date
        var from: Rank
        var to: Rank
        var id: String { "\(workoutId)|\(templateId)" }
    }

    struct Point: Hashable, Identifiable {
        var workoutId: String
        var date: Date
        var gsr: Double
        var id: String { workoutId }
    }

    struct Result: Hashable {
        var rankUps: [RankUp]
        /// Global rating after each workout that had ranked sets, oldest first.
        var gsr: [Point]
    }

    /// Walks the workouts in date order. A rank-up is an exercise whose best score moves it to a
    /// higher division or tier; the first time an exercise is logged sets its rank without one.
    static func run(_ samples: [RankedSetSample], catalog: StrengthCatalog) -> Result {
        let byWorkout = Dictionary(grouping: samples, by: \.workoutId)
        let order = byWorkout.keys.sorted { a, b in
            let da = byWorkout[a]?.first?.date ?? .distantPast, db = byWorkout[b]?.first?.date ?? .distantPast
            return da == db ? a < b : da < db
        }
        var best: [String: Double] = [:]
        var rankUps: [RankUp] = []
        var points: [Point] = []
        for workoutId in order {
            guard let sets = byWorkout[workoutId], let date = sets.first?.date else { continue }
            var workoutBest: [String: Double] = [:]
            for s in sets { workoutBest[s.templateId] = max(workoutBest[s.templateId] ?? 0, s.score) }
            for (templateId, score) in workoutBest.sorted(by: { $0.key < $1.key }) {
                if let previous = best[templateId] {
                    if score > previous {
                        if let from = StrengthEngine.rank(score: previous), let to = StrengthEngine.rank(score: score), from < to {
                            rankUps.append(RankUp(workoutId: workoutId, templateId: templateId, date: date, from: from, to: to))
                        }
                        best[templateId] = score
                    }
                } else {
                    best[templateId] = score
                }
            }
            let muscles = StrengthEngine.muscleScores(bestByExercise: best, catalog: catalog)
            if let gsr = StrengthEngine.gsr(Array(muscles.values)) {
                points.append(Point(workoutId: workoutId, date: date, gsr: gsr))
            }
        }
        return Result(rankUps: rankUps, gsr: points)
    }
}
