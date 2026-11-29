import Foundation

/// Plate calculator (S12). Works in whatever unit it is given (kg or lb), per side.
enum PlateMath {
    struct Result: Equatable {
        /// Plates on each side, heaviest first.
        var perSide: [Double]
        /// Bar plus both sides.
        var total: Double
        var isExact: Bool
    }

    /// Greedy fill, which is exact for standard plate sets. Uses hundredths to avoid float drift.
    static func load(target: Double, bar: Double, available: [Double]) -> Result {
        let plates = available.filter { $0 > 0 }.sorted(by: >)
        var remaining = Int(((target - bar) / 2 * 100).rounded())
        var perSide: [Double] = []
        if remaining > 0 {
            for plate in plates {
                let p = Int((plate * 100).rounded())
                guard p > 0 else { continue }
                while remaining >= p {
                    perSide.append(plate)
                    remaining -= p
                }
            }
        }
        let total = bar + 2 * perSide.reduce(0, +)
        return Result(perSide: perSide, total: total, isExact: abs(total - target) < 0.005)
    }
}

/// Warm-up set calculator (S13).
enum WarmupMath {
    struct WarmupSet: Equatable {
        var weight: Double
        var reps: Int
    }

    /// Weights as a share of the working weight, rounded to `step`, never under `minimum`
    /// (the empty bar) and never repeated. Steps at 100 % or more are skipped.
    static func sets(working: Double, steps: [WarmupStep], step: Double, minimum: Double) -> [WarmupSet] {
        guard working > 0 else { return [] }
        var out: [WarmupSet] = []
        for s in steps where s.percent > 0 && s.percent < 100 && s.reps > 0 {
            let raw = working * s.percent / 100
            let rounded = step > 0 ? (raw / step).rounded() * step : raw
            let weight = max(minimum, rounded)
            guard weight < working else { continue }
            if let last = out.last, abs(last.weight - weight) < 0.001 { continue }
            out.append(WarmupSet(weight: weight, reps: s.reps))
        }
        return out
    }
}

/// Training streak: consecutive weeks with at least one workout. The current week counts
/// once it has a workout; until then the streak runs up to last week.
enum Streak {
    static func weeks(_ dates: [Date], calendar: Calendar, now: Date = Date()) -> Int {
        let starts = Set(dates.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start })
        guard var cursor = calendar.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        if !starts.contains(cursor) {
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { return 0 }
            cursor = previous
        }
        var count = 0
        while starts.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }
}

/// Comma-separated export (F14). One row per logged set.
enum CSV {
    static func field(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    static func line(_ values: [String]) -> String {
        values.map(field).joined(separator: ",")
    }
}
