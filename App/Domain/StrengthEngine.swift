import Foundation
import GRDB

// Ranked strength: effective load, capped Epley 1RM, 1–1000+ score, 9 tiers with divisions and LP,
// per-muscle scores and the global strength rating (GSR). Pure logic: no UI, no database.
// Rules: replica/ranked-phase1.md. Standards: Resources/ranked_exercises_male.json (male calibration only).

/// How the weight typed in a set row turns into the load that is scored.
enum WeightInputMode: String, Codable, CaseIterable, Hashable, DatabaseValueConvertible {
    /// The weight typed is the whole load (barbell, machine stack).
    case total
    /// One dumbbell or one cable handle is typed; the load is twice that.
    case perHand = "per_hand"
    /// One side is typed and the standards are calibrated on one side.
    case unilateral
    /// Body weight × multiplier, plus the weight typed (added load; 0 = body weight only; negative = assisted).
    case bodyweightPlusAdded = "bodyweight_plus_added"
}

/// What the scoring needs to know about an exercise to compute its load.
struct LoadProfile: Hashable {
    var mode: WeightInputMode = .total
    var bwMultiplier: Double = 0

    static let total = LoadProfile()
}

/// The 16 muscles of the ranked body graph (finer than `Muscle`: three deltoid heads).
enum RankMuscle: String, Codable, CaseIterable, Hashable, Identifiable {
    case chest, lats
    case upperBack = "upper_back"
    case lowerBack = "lower_back"
    case traps
    case frontDelts = "front_delts"
    case sideDelts = "side_delts"
    case rearDelts = "rear_delts"
    case quads, hamstrings, glutes, calves, biceps, triceps, abs, forearms

    var id: String { rawValue }

    /// The library muscle it belongs to (filters, stats and recovery keep the 20-muscle list).
    var legacy: Muscle {
        switch self {
        case .chest: return .chest
        case .lats: return .lats
        case .upperBack: return .upperBack
        case .lowerBack: return .lowerBack
        case .traps: return .traps
        case .frontDelts, .sideDelts, .rearDelts: return .shoulders
        case .quads: return .quadriceps
        case .hamstrings: return .hamstrings
        case .glutes: return .glutes
        case .calves: return .calves
        case .biceps: return .biceps
        case .triceps: return .triceps
        case .abs: return .abdominals
        case .forearms: return .forearms
        }
    }

    var displayName: String {
        switch self {
        case .chest: return String(localized: "Chest")
        case .lats: return String(localized: "Lats")
        case .upperBack: return String(localized: "Upper back")
        case .lowerBack: return String(localized: "Lower back")
        case .traps: return String(localized: "Traps")
        case .frontDelts: return String(localized: "Front delts")
        case .sideDelts: return String(localized: "Side delts")
        case .rearDelts: return String(localized: "Rear delts")
        case .quads: return String(localized: "Quadriceps")
        case .hamstrings: return String(localized: "Hamstrings")
        case .glutes: return String(localized: "Glutes")
        case .calves: return String(localized: "Calves")
        case .biceps: return String(localized: "Biceps")
        case .triceps: return String(localized: "Triceps")
        case .abs: return String(localized: "Abdominals")
        case .forearms: return String(localized: "Forearms")
        }
    }
}

/// Equipment as the ranked catalogue names it. The database keeps its own list (no cable, no bodyweight).
enum CatalogEquipment: String, Codable, Hashable {
    case barbell, dumbbell, cable, machine, bodyweight

    var stored: Equipment {
        switch self {
        case .barbell: return .barbell
        case .dumbbell: return .dumbbell
        case .cable, .machine: return .machine
        case .bodyweight: return .noEquipment
        }
    }

    var displayName: String {
        switch self {
        case .barbell: return String(localized: "Barbell")
        case .dumbbell: return String(localized: "Dumbbell")
        case .cable: return String(localized: "Cable")
        case .machine: return String(localized: "Machine")
        case .bodyweight: return String(localized: "Bodyweight")
        }
    }

    var symbol: String {
        switch self {
        case .barbell, .dumbbell: return "dumbbell.fill"
        case .cable: return "cable.connector"
        case .machine: return "gearshape.fill"
        case .bodyweight: return "figure.strengthtraining.functional"
        }
    }
}

// MARK: - Catalogue

/// The bundled ranked exercises with their male strength standards.
struct StrengthCatalog: Decodable {
    struct Entry: Decodable, Hashable, Identifiable {
        let id: String
        let name: String
        let equipment: CatalogEquipment
        let weightInputMode: WeightInputMode
        let bwMultiplier: Double
        let isRanked: Bool
        let defaultRestSeconds: Int
        let primaryMuscles: [RankMuscle]
        let secondaryMuscles: [RankMuscle]
        /// Ratio of 1RM to body weight at scores 100, 200, … 900.
        let ratiosMale: [Double]

        var profile: LoadProfile { LoadProfile(mode: weightInputMode, bwMultiplier: bwMultiplier) }

        /// Type of the set rows: weight and reps, with negative weight allowed for body weight + added load.
        var exerciseType: ExerciseType {
            weightInputMode == .bodyweightPlusAdded ? .bodyweightAssistedReps : .weightReps
        }

        var legacyPrimary: Muscle { primaryMuscles.first?.legacy ?? .other }

        /// Every other muscle it works, in library terms, without duplicates or the primary one.
        var legacySecondary: [Muscle] {
            var seen: Set<Muscle> = [legacyPrimary]
            var out: [Muscle] = []
            for m in (primaryMuscles.dropFirst() + secondaryMuscles).map(\.legacy) where !seen.contains(m) {
                seen.insert(m)
                out.append(m)
            }
            return out
        }
    }

    static let resourceName = "ranked_exercises_male"

    let version: String
    let scoreAnchors: [Double]
    let exercises: [Entry]
    private let byId: [String: Entry]

    private enum CodingKeys: String, CodingKey { case version, scoreAnchors, exercises }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(String.self, forKey: .version)
        scoreAnchors = try c.decode([Double].self, forKey: .scoreAnchors)
        exercises = try c.decode([Entry].self, forKey: .exercises)
        byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    init(version: String, scoreAnchors: [Double] = StrengthEngine.defaultAnchors, exercises: [Entry]) {
        self.version = version
        self.scoreAnchors = scoreAnchors
        self.exercises = exercises
        byId = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func entry(_ id: String) -> Entry? { byId[id] }

    static func decode(_ text: String) throws -> StrengthCatalog {
        try JSONDecoder().decode(StrengthCatalog.self, from: Data(text.utf8))
    }

    static func bundledText() throws -> String {
        try AppDatabase.bundledText(resourceName, ext: "json")
    }

    /// Loaded once. A missing or broken file is a build mistake, so it fails loudly in debug builds.
    static let shared: StrengthCatalog = {
        do {
            return try decode(bundledText())
        } catch {
            assertionFailure("Ranked catalogue missing or invalid: \(error)")
            return StrengthCatalog(version: "0", exercises: [])
        }
    }()
}

// MARK: - Ranks

enum RankTier: Int, CaseIterable, Hashable, Comparable, Identifiable {
    case wood, bronze, silver, gold, platinum, diamond, champion, titan, olympian

    var id: Int { rawValue }

    static func < (a: RankTier, b: RankTier) -> Bool { a.rawValue < b.rawValue }

    var name: String {
        switch self {
        case .wood: return "Wood"
        case .bronze: return "Bronze"
        case .silver: return "Silver"
        case .gold: return "Gold"
        case .platinum: return "Platinum"
        case .diamond: return "Diamond"
        case .champion: return "Champion"
        case .titan: return "Titan"
        case .olympian: return "Olympian"
        }
    }

    /// Colours as 0xRRGGBB: main, three gradient stops (left → right), border.
    var palette: (main: UInt32, gradient: [UInt32], border: UInt32) {
        switch self {
        case .wood: return (0x8B5A2B, [0x4A321F, 0x7C5230, 0x4A321F], 0xA47148)
        case .bronze: return (0xCD7F32, [0x5C3416, 0xB86B2B, 0x5C3416], 0xE09145)
        case .silver: return (0xCBD5E1, [0x475569, 0x94A3B8, 0x475569], 0xE2E8F0)
        case .gold: return (0xEAB308, [0x856414, 0xD4AF37, 0x9A741B], 0xFACC15)
        case .platinum: return (0x2DD4BF, [0x115E59, 0x2DD4BF, 0x134E4A], 0x5EEAD4)
        case .diamond: return (0x38BDF8, [0x0C4A6E, 0x38BDF8, 0x075985], 0x7DD3FC)
        case .champion: return (0xA855F7, [0x4C1D95, 0x9333EA, 0x3B0764], 0xC084FC)
        case .titan: return (0xF43F5E, [0x7F1D1D, 0xE11D48, 0x6B1220], 0xFB7185)
        case .olympian: return (0xFDE047, [0x312E81, 0xF59E0B, 0x06B6D4], 0xFEF08A)
        }
    }
}

enum RankDivision: Int, CaseIterable, Hashable, Comparable {
    case one = 1, two, three

    static func < (a: RankDivision, b: RankDivision) -> Bool { a.rawValue < b.rawValue }

    var roman: String {
        switch self {
        case .one: return "I"
        case .two: return "II"
        case .three: return "III"
        }
    }
}

struct Rank: Hashable, Comparable {
    var tier: RankTier
    /// nil for Olympian.
    var division: RankDivision?
    /// League points inside the division: 0–99 (no ceiling for Olympian).
    var lp: Int

    /// Higher tier, or same tier and higher division. LP does not count.
    static func < (a: Rank, b: Rank) -> Bool {
        if a.tier != b.tier { return a.tier < b.tier }
        return (a.division?.rawValue ?? 0) < (b.division?.rawValue ?? 0)
    }

    /// "Gold III", "Olympian".
    var title: String {
        division.map { "\(tier.name) \($0.roman)" } ?? tier.name
    }

    /// "Gold III · 87 LP".
    var label: String { "\(title) · \(lp) LP" }
}

// MARK: - Engine

enum StrengthEngine {
    static let defaultAnchors: [Double] = [100, 200, 300, 400, 500, 600, 700, 800, 900]
    /// Reps (plus reps in reserve) beyond this add nothing to the estimate.
    static let repCap = 30

    // A. Effective load

    /// The load that is scored, in kg. nil when it cannot be known (no weight typed, or body weight
    /// needed and unknown).
    static func effectiveLoad(weightKg: Double?, profile: LoadProfile, bodyweightKg: Double?) -> Double? {
        switch profile.mode {
        case .total, .unilateral:
            return weightKg
        case .perHand:
            return weightKg.map { $0 * 2 }
        case .bodyweightPlusAdded:
            guard let bw = bodyweightKg, bw > 0 else { return nil }
            return bw * profile.bwMultiplier + (weightKg ?? 0)
        }
    }

    // B. Estimated 1RM (Epley, capped)

    /// Reps in reserve from the RPE field (RPE 8 = 2 in reserve). No RPE = 0.
    static func rir(fromRPE rpe: Double?) -> Double {
        guard let rpe else { return 0 }
        return max(0, 10 - rpe)
    }

    /// load × (1 + min(reps + RIR, 30) / 30). nil for no load or no reps.
    static func e1RM(load: Double, reps: Int, rir: Double = 0) -> Double? {
        guard load > 0, reps >= 1 else { return nil }
        let effective = min(Double(reps) + max(0, rir), Double(repCap))
        return load * (1 + effective / 30)
    }

    /// Sets that count for scores and records: ticked and not warm-ups.
    static func isWorkingSet(_ set: WorkoutSet) -> Bool {
        set.completed && set.type != .warmup
    }

    /// 1RM of one working set; nil for warm-ups, unticked sets and sets without load or reps.
    static func e1RM(of set: WorkoutSet, profile: LoadProfile, bodyweightKg: Double?) -> Double? {
        guard isWorkingSet(set), let reps = set.reps,
              let load = effectiveLoad(weightKg: set.weightKg, profile: profile, bodyweightKg: bodyweightKg) else { return nil }
        return e1RM(load: load, reps: reps, rir: rir(fromRPE: set.rpe))
    }

    // C. Score

    /// 1 to 1000+ by linear interpolation between the standards; 0 when the ratio is 0 or less.
    static func score(ratio: Double, ratios: [Double], anchors: [Double] = defaultAnchors) -> Double {
        guard ratio > 0, ratios.count == anchors.count, ratios.count >= 2, let first = ratios.first, first > 0 else { return 0 }
        if ratio < first {
            return 1 + (ratio / first) * 99
        }
        let last = ratios.count - 1
        for i in 0..<last where ratios[i] <= ratio && ratio <= ratios[i + 1] {
            return anchors[i] + (ratio - ratios[i]) / (ratios[i + 1] - ratios[i]) * 100
        }
        // Past the last standard: keep the last slope, no ceiling.
        return anchors[last] + (ratio - ratios[last]) / (ratios[last] - ratios[last - 1]) * 100
    }

    static func score(e1RM: Double, bodyweightKg: Double, ratios: [Double]) -> Double {
        guard bodyweightKg > 0 else { return 0 }
        return score(ratio: e1RM / bodyweightKg, ratios: ratios)
    }

    /// Score of one set, or nil when it does not count.
    static func score(of set: WorkoutSet, entry: StrengthCatalog.Entry, bodyweightKg: Double?) -> Double? {
        guard entry.isRanked, let bw = bodyweightKg, bw > 0,
              let orm = e1RM(of: set, profile: entry.profile, bodyweightKg: bw) else { return nil }
        let s = score(e1RM: orm, bodyweightKg: bw, ratios: entry.ratiosMale)
        return s > 0 ? s : nil
    }

    // D. Rank

    /// Tier, division and LP of a score. nil (unranked) below 1.
    static func rank(score: Double) -> Rank? {
        guard score >= 1, score.isFinite else { return nil }
        if score >= 900 {
            return Rank(tier: .olympian, division: nil, lp: Int((score - 900).rounded(.down)))
        }
        if score < 200 {
            // Wood spans 1–199: I = [1, 67), II = [67, 134), III = [134, 200).
            let bounds: [(Double, Double, RankDivision)] = [(1, 67, .one), (67, 134, .two), (134, 200, .three)]
            let (lo, hi, division) = bounds.first { score < $0.1 } ?? bounds[2]
            return Rank(tier: .wood, division: division, lp: lp((score - lo) / (hi - lo) * 100))
        }
        let tierIndex = min(Int(score / 100), 8) - 1          // 200 → bronze (1) … 800 → titan (7)
        let tier = RankTier(rawValue: tierIndex) ?? .titan
        let offset = score - Double(tierIndex + 1) * 100
        let third = 33.333
        if offset < third {
            return Rank(tier: tier, division: .one, lp: lp(offset / third * 100))
        } else if offset < 66.667 {
            return Rank(tier: tier, division: .two, lp: lp((offset - third) / third * 100))
        } else {
            return Rank(tier: tier, division: .three, lp: lp((offset - 66.667) / third * 100))
        }
    }

    private static func lp(_ value: Double) -> Int {
        min(99, max(0, Int(value.rounded(.down))))
    }

    // E. Muscles and GSR

    /// One muscle from the best scores of the ranked exercises that train it as a primary muscle.
    /// nil when none was logged (unranked).
    static func muscleScore(_ exerciseScores: [Double]) -> Double? {
        let scores = exerciseScores.filter { $0 > 0 }.sorted(by: >)
        guard let first = scores.first else { return nil }
        guard scores.count >= 2 else { return first }
        let top2 = (scores[0] + scores[1]) / 2
        let all = scores.reduce(0, +) / Double(scores.count)
        return 0.7 * top2 + 0.3 * all
    }

    /// Score of each of the 16 muscles from each exercise's best score. Muscles left out are unranked.
    static func muscleScores(bestByExercise: [String: Double], catalog: StrengthCatalog) -> [RankMuscle: Double] {
        var byMuscle: [RankMuscle: [Double]] = [:]
        for (id, best) in bestByExercise where best > 0 {
            guard let entry = catalog.entry(id), entry.isRanked else { continue }
            for m in Set(entry.primaryMuscles) { byMuscle[m, default: []].append(best) }
        }
        return byMuscle.compactMapValues(muscleScore)
    }

    /// Weighted mean of the ranked muscles: the top half (rounded up) weighs 1.3, the rest 0.7.
    static func gsr(_ muscleScores: [Double]) -> Double? {
        let scores = muscleScores.filter { $0 > 0 }.sorted(by: >)
        guard !scores.isEmpty else { return nil }
        let topCount = Int((Double(scores.count) / 2).rounded(.up))
        var sum = 0.0
        var weights = 0.0
        for (i, s) in scores.enumerated() {
            let w = i < topCount ? 1.3 : 0.7
            sum += s * w
            weights += w
        }
        return sum / weights
    }

    // Calculator

    struct Simulation: Hashable {
        var load: Double
        var e1RM: Double
        var ratio: Double
        var score: Double
        var rank: Rank?
    }

    /// What a set would score, without saving anything.
    static func simulate(entry: StrengthCatalog.Entry, weightKg: Double, reps: Int, rir: Double = 0,
                         bodyweightKg: Double) -> Simulation? {
        guard bodyweightKg > 0,
              let load = effectiveLoad(weightKg: weightKg, profile: entry.profile, bodyweightKg: bodyweightKg),
              let orm = e1RM(load: load, reps: reps, rir: rir) else { return nil }
        let s = score(e1RM: orm, bodyweightKg: bodyweightKg, ratios: entry.ratiosMale)
        return Simulation(load: load, e1RM: orm, ratio: orm / bodyweightKg, score: s, rank: rank(score: s))
    }

    /// The weight to type (in kg, as the exercise is entered) to reach a score, at a rep count.
    /// Used by the calculator to show the next division's target.
    static func weightNeeded(for targetScore: Double, entry: StrengthCatalog.Entry, reps: Int, rir: Double = 0,
                             bodyweightKg: Double) -> Double? {
        guard bodyweightKg > 0, reps >= 1, let ratio = ratio(forScore: targetScore, ratios: entry.ratiosMale) else { return nil }
        let effective = min(Double(reps) + max(0, rir), Double(repCap))
        let load = ratio * bodyweightKg / (1 + effective / 30)
        switch entry.weightInputMode {
        case .total, .unilateral: return load
        case .perHand: return load / 2
        case .bodyweightPlusAdded: return load - bodyweightKg * entry.bwMultiplier
        }
    }

    /// Inverse of `score(ratio:ratios:)`.
    static func ratio(forScore s: Double, ratios: [Double], anchors: [Double] = defaultAnchors) -> Double? {
        guard s >= 1, ratios.count == anchors.count, ratios.count >= 2 else { return nil }
        if s < anchors[0] { return (s - 1) / 99 * ratios[0] }
        let last = ratios.count - 1
        for i in 0..<last where anchors[i] <= s && s <= anchors[i + 1] {
            return ratios[i] + (s - anchors[i]) / 100 * (ratios[i + 1] - ratios[i])
        }
        return ratios[last] + (s - anchors[last]) / 100 * (ratios[last] - ratios[last - 1])
    }

    /// The lowest score of the division after this rank (nil past Titan III: Olympian has none).
    static func nextDivisionScore(after rank: Rank) -> Double? {
        switch rank.tier {
        case .olympian: return nil
        case .wood:
            switch rank.division {
            case .one: return 67
            case .two: return 134
            default: return 200
            }
        default:
            let base = Double(rank.tier.rawValue + 1) * 100
            switch rank.division {
            case .one: return base + 33.333
            case .two: return base + 66.667
            default: return base + 100
            }
        }
    }
}
