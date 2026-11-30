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

/// Double progression: work inside a rep range; when every working set reaches the top of the
/// range, add weight and drop back to the bottom; otherwise keep the weight and add a rep.
enum Overload {
    struct Suggestion: Equatable {
        var weightKg: Double
        var reps: Int
        var increased: Bool
    }

    static let defaultRange = 6...12

    static func isLowerBody(_ m: Muscle) -> Bool {
        [.quadriceps, .hamstrings, .glutes, .calves, .adductors, .abductors, .lowerBack].contains(m)
    }

    /// `lastSession`: completed sets of the last time. Only weight × reps exercises get a suggestion.
    static func suggest(lastSession: [WorkoutSet], type: ExerciseType, primary: Muscle, equipment: Equipment,
                        range: ClosedRange<Int> = defaultRange, unit: WeightUnit) -> Suggestion? {
        guard type == .weightReps else { return nil }
        let working = lastSession.filter { $0.type != .warmup && $0.completed && ($0.weightKg ?? 0) > 0 && ($0.reps ?? 0) > 0 }
        guard let top = working.max(by: { ($0.weightKg ?? 0, $0.reps ?? 0) < ($1.weightKg ?? 0, $1.reps ?? 0) }),
              let weight = top.weightKg else { return nil }
        let atTopWeight = working.filter { abs(($0.weightKg ?? 0) - weight) < 0.01 }
        let minReps = atTopWeight.compactMap(\.reps).min() ?? 0
        if minReps >= range.upperBound {
            let step: Double
            switch (unit, equipment) {
            case (.kg, .dumbbell): step = 2
            case (.kg, _): step = isLowerBody(primary) ? 5 : 2.5
            case (.lbs, _): step = (isLowerBody(primary) ? 10 : 5) * WeightUnit.kgPerPound
            }
            return Suggestion(weightKg: weight + step, reps: range.lowerBound, increased: true)
        }
        return Suggestion(weightKg: weight, reps: max(range.lowerBound, minReps + 1), increased: false)
    }
}
