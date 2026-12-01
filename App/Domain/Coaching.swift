import Foundation

/// Plain algorithms, no AI: body metrics, muscle recovery and load progression.

enum BodyMetrics {
    /// Body mass index: kg / m².
    static func bmi(weightKg: Double, heightCm: Double) -> Double? {
        guard weightKg > 0, heightCm > 0 else { return nil }
        let m = heightCm / 100
        return weightKg / (m * m)
    }

    /// WHO adult categories.
    static func bmiCategory(_ bmi: Double) -> String {
        switch bmi {
        case ..<18.5: return String(localized: "Underweight")
        case ..<25: return String(localized: "Healthy weight")
        case ..<30: return String(localized: "Overweight")
        default: return String(localized: "Obese")
        }
    }

    /// Relative strength: estimated 1RM divided by body weight (e.g. 1.5 = one and a half times your weight).
    static func relativeStrength(oneRepMaxKg: Double, bodyWeightKg: Double) -> Double? {
        guard oneRepMaxKg > 0, bodyWeightKg > 0 else { return nil }
        return oneRepMaxKg / bodyWeightKg
    }
}

/// Muscle recovery: each set adds fatigue to its muscles (secondary muscles half), which fades
/// exponentially. Big muscles take longer. A muscle is "ready" once fatigue is under 20 % of capacity.
enum Recovery {
    struct Load {
        var muscle: Muscle
        var sets: Double
        var date: Date
    }

    struct Status: Identifiable, Hashable {
        var muscle: Muscle
        /// 0 = exhausted, 1 = fully recovered.
        var recovered: Double
        /// Hours until 80 % recovered (0 when already there).
        var hoursToReady: Double
        var id: Muscle { muscle }
    }

    /// Sets that make a muscle "fully" fatigued.
    static let capacity = 10.0

    /// Half-life-like constant in hours (time for fatigue to drop to 37 %).
    static func tau(_ m: Muscle) -> Double {
        switch m {
        case .quadriceps, .hamstrings, .glutes, .lowerBack, .lats, .upperBack, .chest, .fullBody: return 36
        default: return 24
        }
    }

    static func status(_ loads: [Load], now: Date = Date()) -> [Status] {
        var fatigue: [Muscle: Double] = [:]
        for l in loads where l.date <= now {
            let hours = now.timeIntervalSince(l.date) / 3600
            fatigue[l.muscle, default: 0] += l.sets * exp(-hours / tau(l.muscle))
        }
        return fatigue.map { muscle, f in
            let recovered = max(0, min(1, 1 - f / capacity))
            let threshold = 0.2 * capacity
            let hours = f > threshold ? tau(muscle) * log(f / threshold) : 0
            return Status(muscle: muscle, recovered: recovered, hoursToReady: hours)
        }
        .filter { $0.recovered < 0.97 }   // 97 % and up counts as recovered
        .sorted { $0.recovered < $1.recovered }
    }
}

/// Progressive overload from your recent sessions (plain rules, no AI).
///
/// Double progression first: work inside a rep range; when every working set reaches the top,
/// add weight and go back to the bottom; otherwise add a rep. On top of that it watches for
/// stagnation: the estimated 1RM not beating its best by more than 1 % across sessions.
/// After 3 flat sessions it proposes a small jump; after 5, a lighter week (-10 %) to rebuild.
enum Overload {
    enum Reason: Equatable {
        /// Every working set reached the top of the rep range.
        case topOfRange
        /// Still improving: add a rep at the same weight.
        case progressing
        /// This many sessions at the same level: small weight jump.
        case stalled(Int)
        /// This many sessions at the same level: lighter week to rebuild.
        case deload(Int)
    }

    struct Suggestion: Equatable {
        var weightKg: Double
        var reps: Int
        var increased: Bool
        var reason: Reason = .progressing

        static func == (a: Suggestion, b: Suggestion) -> Bool {
            abs(a.weightKg - b.weightKg) < 0.01 && a.reps == b.reps && a.increased == b.increased
        }
    }

    /// Top working weight of a session, the fewest reps done at it, and the best estimated 1RM.
    struct Performance {
        var weightKg: Double
        var minReps: Int
        var bestOneRepMax: Double
    }

    static let defaultRange = 6...12

    static func isLowerBody(_ m: Muscle) -> Bool {
        [.quadriceps, .hamstrings, .glutes, .calves, .adductors, .abductors, .lowerBack].contains(m)
    }

    static func performance(_ sets: [WorkoutSet]) -> Performance? {
        let working = sets.filter { $0.type != .warmup && $0.completed && ($0.weightKg ?? 0) > 0 && ($0.reps ?? 0) > 0 }
        guard let top = working.map({ $0.weightKg ?? 0 }).max() else { return nil }
        let minReps = working.filter { abs(($0.weightKg ?? 0) - top) < 0.01 }.compactMap(\.reps).min() ?? 0
        let best = working.compactMap { s in s.weightKg.flatMap { w in s.reps.flatMap { Metrics.estimatedOneRepMax(weightKg: w, reps: $0) } } }.max()
            ?? top
        return Performance(weightKg: top, minReps: minReps, bestOneRepMax: best)
    }

    /// Weight step in the user's unit.
    static func step(unit: WeightUnit, equipment: Equipment, primary: Muscle, small: Bool) -> Double {
        let lower = isLowerBody(primary)
        switch (unit, equipment) {
        case (.kg, .dumbbell): return small ? 1 : 2
        case (.kg, _): return small ? (lower ? 2.5 : 1.25) : (lower ? 5 : 2.5)
        case (.lbs, _): return small ? (lower ? 5 : 2.5) : (lower ? 10 : 5)
        }
    }

    /// `history`: completed sets of past sessions, oldest first. Only weight × reps exercises get one.
    static func analyze(history: [[WorkoutSet]], type: ExerciseType, primary: Muscle, equipment: Equipment,
                        range: ClosedRange<Int> = defaultRange, unit: WeightUnit) -> Suggestion? {
        guard type == .weightReps else { return nil }
        let perfs = history.suffix(8).compactMap(performance)
        guard let last = perfs.last else { return nil }
        let lastShown = unit.fromKg(last.weightKg)
        func kg(_ shown: Double) -> Double { unit.toKg(shown) }

        if last.minReps >= range.upperBound {
            let up = lastShown + step(unit: unit, equipment: equipment, primary: primary, small: false)
            return Suggestion(weightKg: kg(up), reps: range.lowerBound, increased: true, reason: .topOfRange)
        }

        var best = 0.0
        var stalled = 0
        for p in perfs {
            if p.bestOneRepMax > best * 1.01 { best = p.bestOneRepMax; stalled = 0 } else { stalled += 1 }
        }
        let flatSessions = stalled + 1
        let small = step(unit: unit, equipment: equipment, primary: primary, small: true)

        if stalled >= 4 {
            let lighter = max(small, (lastShown * 0.9 / small).rounded() * small)
            return Suggestion(weightKg: kg(lighter), reps: min(range.upperBound, max(range.lowerBound, last.minReps + 2)),
                              increased: false, reason: .deload(flatSessions))
        }
        if stalled >= 2 {
            return Suggestion(weightKg: kg(lastShown + small), reps: max(range.lowerBound, last.minReps - 1),
                              increased: true, reason: .stalled(flatSessions))
        }
        return Suggestion(weightKg: last.weightKg, reps: max(range.lowerBound, last.minReps + 1), increased: false,
                          reason: .progressing)
    }

    /// One session only (kept for callers that have just the last time).
    static func suggest(lastSession: [WorkoutSet], type: ExerciseType, primary: Muscle, equipment: Equipment,
                        range: ClosedRange<Int> = defaultRange, unit: WeightUnit) -> Suggestion? {
        analyze(history: [lastSession], type: type, primary: primary, equipment: equipment, range: range, unit: unit)
    }
}
