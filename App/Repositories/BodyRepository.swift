import Foundation
import GRDB

// Body measurements (S21), profile metrics and recovery inputs.

struct BodyMeasurement: Codable, FetchableRecord, PersistableRecord, Identifiable, Hashable {
    static let databaseTableName = "body_measurement"
    /// Local day, "YYYY-MM-DD".
    var date: String
    var weightKg: Double?
    var fatPercent: Double?
    var waistCm: Double?
    var chestCm: Double?
    var hipsCm: Double?
    var leftBicepCm: Double?
    var leftThighCm: Double?
    var neckCm: Double? = nil
    var shoulderCm: Double? = nil
    var abdomenCm: Double? = nil
    var rightBicepCm: Double? = nil
    var leftForearmCm: Double? = nil
    var rightForearmCm: Double? = nil
    var rightThighCm: Double? = nil
    var leftCalfCm: Double? = nil
    var rightCalfCm: Double? = nil
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var id: String { date }

    enum CodingKeys: String, CodingKey {
        case date
        case weightKg = "weight_kg"
        case fatPercent = "fat_percent"
        case waistCm = "waist_cm"
        case chestCm = "chest_cm"
        case hipsCm = "hips_cm"
        case leftBicepCm = "left_bicep_cm"
        case leftThighCm = "left_thigh_cm"
        case neckCm = "neck_cm"
        case shoulderCm = "shoulder_cm"
        case abdomenCm = "abdomen_cm"
        case rightBicepCm = "right_bicep_cm"
        case leftForearmCm = "left_forearm_cm"
        case rightForearmCm = "right_forearm_cm"
        case rightThighCm = "right_thigh_cm"
        case leftCalfCm = "left_calf_cm"
        case rightCalfCm = "right_calf_cm"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    static func key(for day: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    var day: Date {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? Date()
    }
}

/// Best estimated 1RM of a lift, for relative strength.
struct LiftStrength: Identifiable, Hashable {
    let templateId: String
    let title: String
    let oneRepMaxKg: Double
    var id: String { templateId }
}

extension AppDatabase {
    func measurements() throws -> [BodyMeasurement] {
        try writer.read { db in try BodyMeasurement.order(Column("date").desc).fetchAll(db) }
    }

    /// One entry per day: saving on a day that has one updates it.
    func saveMeasurement(_ m: BodyMeasurement) throws {
        var entry = m
        entry.updatedAt = Date()
        try writer.write { db in
            if try BodyMeasurement.fetchOne(db, key: m.date) != nil {
                try entry.update(db)
            } else {
                try entry.insert(db)
            }
        }
    }

    func deleteMeasurement(date: String) throws {
        try writer.write { db in _ = try BodyMeasurement.deleteOne(db, key: date) }
    }

    func latestBodyWeightKg() throws -> Double? {
        try writer.read { db in
            try Double.fetchOne(db, sql: "SELECT weight_kg FROM body_measurement WHERE weight_kg IS NOT NULL ORDER BY date DESC LIMIT 1")
        }
    }

    /// Best estimated 1RM (effective load) per exercise for the lifts you train most (weight × reps only).
    func topLifts(limit: Int = 5) throws -> [LiftStrength] {
        try writer.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT t.id, t.title, t.weight_input_mode, t.bw_multiplier, s.weight_kg, s.reps, s.rpe
                FROM workout_set s
                JOIN workout_exercise e ON e.id = s.workout_exercise_id
                JOIN workout w ON w.id = e.workout_id
                JOIN exercise_template t ON t.id = e.exercise_template_id
                WHERE w.is_in_progress = 0 AND s.completed = 1 AND s.type != 'warmup'
                  AND t.type = 'weight_reps' AND s.weight_kg > 0 AND s.reps >= 1
                """)
            var best: [String: (title: String, orm: Double, count: Int)] = [:]
            for row in rows {
                let id: String = row["id"]
                let title: String = row["title"]
                let w: Double = row["weight_kg"]
                let r: Int = row["reps"]
                let rpe: Double? = row["rpe"]
                let profile = LoadProfile(mode: row["weight_input_mode"], bwMultiplier: row["bw_multiplier"])
                guard let load = StrengthEngine.effectiveLoad(weightKg: w, profile: profile, bodyweightKg: nil),
                      let orm = Metrics.estimatedOneRepMax(weightKg: load, reps: r, rir: StrengthEngine.rir(fromRPE: rpe))
                else { continue }
                let current = best[id]
                best[id] = (title, max(current?.orm ?? 0, orm), (current?.count ?? 0) + 1)
            }
            return best.sorted { $0.value.count > $1.value.count }.prefix(limit)
                .map { LiftStrength(templateId: $0.key, title: $0.value.title, oneRepMaxKg: $0.value.orm) }
                .sorted { $0.oneRepMaxKg > $1.oneRepMaxKg }
        }
    }

    /// Set loads per muscle over the last days, for the recovery model.
    func recoveryLoads(days: Int = 7) throws -> [Recovery.Load] {
        let since = Date().addingTimeInterval(-Double(days) * 86_400)
        return try statsEntries(since: since).flatMap { e -> [Recovery.Load] in
            let end = e.date.addingTimeInterval(Double(e.durationSeconds))
            var loads = [Recovery.Load(muscle: e.primary, sets: Double(e.sets), date: end)]
            for m in e.secondary where m != e.primary {
                loads.append(Recovery.Load(muscle: m, sets: Double(e.sets) / 2, date: end))
            }
            return loads
        }
    }
}
