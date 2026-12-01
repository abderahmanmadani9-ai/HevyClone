import Foundation

enum Metrics {
    /// Volume of one set: weight × reps. Zero for warm-ups (unless included), unfinished sets,
    /// assisted sets (negative weight) and sets without weight or reps.
    static func volume(of set: WorkoutSet, includeWarmups: Bool = false) -> Double {
        guard set.completed else { return 0 }
        if set.type == .warmup && !includeWarmups { return 0 }
        guard let w = set.weightKg, w > 0, let r = set.reps, r > 0 else { return 0 }
        return w * Double(r)
    }

    static func volume(of sets: [WorkoutSet], includeWarmups: Bool = false) -> Double {
        sets.reduce(0) { $0 + volume(of: $1, includeWarmups: includeWarmups) }
    }

    /// Sets that count in stats: completed, and not warm-ups unless included.
    static func countedSets(_ sets: [WorkoutSet], includeWarmups: Bool = false) -> Int {
        sets.filter { $0.completed && (includeWarmups || $0.type != .warmup) }.count
    }

    /// Estimated one-rep max: Epley with reps (plus reps in reserve) capped at 30, the same formula
    /// as the ranks (`StrengthEngine.e1RM`). Pass the effective load for per-hand or body weight exercises.
    static func estimatedOneRepMax(weightKg: Double, reps: Int, rir: Double = 0) -> Double? {
        StrengthEngine.e1RM(load: weightKg, reps: reps, rir: rir)
    }
}
