import Foundation

/// Which record and, for rep maxes, at how many reps.
struct RecordKey: Hashable {
    var kind: RecordKind
    var reps: Int = 0
}

struct RecordBest: Hashable {
    var value: Double
    var workoutId: String
    var setId: String?
    var date: Date
}

/// Personal records, computed from history. Pure logic so it can be tested without a database.
///
/// Rules: warm-ups never count. The first session of an exercise sets the baseline and is not
/// a record; after that, any value that beats the best so far is one (one per kind per session).
/// 1RM is estimated with Epley for 1 to 12 reps.
enum RecordEngine {
    struct Session {
        var workoutId: String
        var date: Date
        /// Completed, non-warm-up sets of this exercise in that workout.
        var sets: [WorkoutSet]
    }

    struct Event: Hashable {
        var key: RecordKey
        var value: Double
        var workoutId: String
        var setId: String?
        var date: Date
    }

    /// Values one set can set a record with.
    static func setValues(_ s: WorkoutSet, type: ExerciseType) -> [RecordKey: Double] {
        var out: [RecordKey: Double] = [:]
        let weight = s.weightKg ?? 0
        let reps = s.reps ?? 0
        switch type {
        case .weightReps:
            if weight > 0 {
                out[RecordKey(kind: .heaviestWeight)] = weight
                if reps > 0 {
                    out[RecordKey(kind: .bestSetVolume)] = weight * Double(reps)
                    out[RecordKey(kind: .repMax, reps: reps)] = weight
                    if let orm = Metrics.estimatedOneRepMax(weightKg: weight, reps: reps) {
                        out[RecordKey(kind: .best1RM)] = orm
                    }
                }
            }
        case .repsOnly, .bodyweightReps, .bodyweightAssistedReps:
            if reps > 0 { out[RecordKey(kind: .mostReps)] = Double(reps) }
        case .weightDuration, .shortDistanceWeight:
            if weight > 0 { out[RecordKey(kind: .heaviestWeight)] = weight }
        case .duration, .distanceDuration:
            break
        }
        if let d = s.durationS, d > 0, type.fields.contains(.duration) {
            out[RecordKey(kind: .longestDuration)] = Double(d)
        }
        if let m = s.distanceM, m > 0, type.fields.contains(.distance) {
            out[RecordKey(kind: .longestDistance)] = m
        }
        return out
    }

    /// Values a whole session can set a record with.
    static func sessionValues(_ sets: [WorkoutSet], type: ExerciseType) -> [RecordKey: Double] {
        var out: [RecordKey: Double] = [:]
        switch type {
        case .weightReps:
            let volume = sets.reduce(0.0) { acc, s in
                guard let w = s.weightKg, w > 0, let r = s.reps, r > 0 else { return acc }
                return acc + w * Double(r)
            }
            if volume > 0 { out[RecordKey(kind: .bestSessionVolume)] = volume }
        case .repsOnly, .bodyweightReps, .bodyweightAssistedReps:
            let reps = sets.reduce(0) { $0 + max(0, $1.reps ?? 0) }
            if reps > 0 { out[RecordKey(kind: .mostSessionReps)] = Double(reps) }
        default:
            break
        }
        return out
    }

    /// Walks the sessions in date order and returns every record broken plus the current bests.
    static func run(_ sessions: [Session], type: ExerciseType) -> (events: [Event], bests: [RecordKey: RecordBest]) {
        var bests: [RecordKey: RecordBest] = [:]
        var events: [Event] = []
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            var sessionBest: [RecordKey: (value: Double, setId: String?)] = [:]
            for s in session.sets where s.completed && s.type != .warmup {
                for (key, value) in setValues(s, type: type) where value > (sessionBest[key]?.value ?? -.infinity) {
                    sessionBest[key] = (value, s.id)
                }
            }
            let counted = session.sets.filter { $0.completed && $0.type != .warmup }
            for (key, value) in sessionValues(counted, type: type) {
                sessionBest[key] = (value, nil)
            }
            for (key, candidate) in sessionBest {
                if let previous = bests[key] {
                    if candidate.value > previous.value + 1e-9 {
                        events.append(Event(key: key, value: candidate.value, workoutId: session.workoutId,
                                            setId: candidate.setId, date: session.date))
                        bests[key] = RecordBest(value: candidate.value, workoutId: session.workoutId,
                                                setId: candidate.setId, date: session.date)
                    }
                } else {
                    bests[key] = RecordBest(value: candidate.value, workoutId: session.workoutId,
                                            setId: candidate.setId, date: session.date)
                }
            }
        }
        return (events, bests)
    }

    /// Records a just-ticked set breaks, against history and the sets already ticked today.
    /// Nothing when the exercise has no history yet (the first session is the baseline).
    static func liveRecords(for set: WorkoutSet, type: ExerciseType,
                            historyBests: [RecordKey: RecordBest],
                            earlierToday: [WorkoutSet]) -> [RecordKind] {
        guard !historyBests.isEmpty, set.completed, set.type != .warmup else { return [] }
        var bar: [RecordKey: Double] = historyBests.mapValues(\.value)
        for s in earlierToday where s.completed && s.type != .warmup && s.id != set.id {
            for (key, value) in setValues(s, type: type) where value > (bar[key] ?? -.infinity) {
                bar[key] = value
            }
        }
        var kinds: [RecordKind] = []
        for (key, value) in setValues(set, type: type) {
            // A rep count never done before is a new baseline, not a record.
            guard let best = bar[key] else { continue }
            if value > best + 1e-9 { kinds.append(key.kind) }
        }
        let order = RecordKind.allCases
        return Array(Set(kinds)).sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! }
    }
}
