import SwiftUI

/// What a set would score on a ranked exercise, without saving anything.
struct RankCalculatorView: View {
    @Environment(WorkoutSession.self) private var session
    var catalog: StrengthCatalog = .shared

    @State private var exerciseId = "barbell_bench_press"
    /// The weight as it is typed for this exercise (per hand, added load…), in kg.
    @State private var weightKg: Double?
    @State private var reps = 5
    @State private var rir = 0
    @State private var bodyweightKg: Double?
    @State private var loaded = false

    private var unit: WeightUnit { session.settings.weightUnit }
    private var entry: StrengthCatalog.Entry? { catalog.entry(exerciseId) ?? catalog.exercises.first }

    private var simulation: StrengthEngine.Simulation? {
        guard let entry, let bw = bodyweightKg else { return nil }
        let typed = weightKg ?? (entry.weightInputMode == .bodyweightPlusAdded ? 0 : nil)
        guard let typed else { return nil }
        return StrengthEngine.simulate(entry: entry, weightKg: typed, reps: reps, rir: Double(rir), bodyweightKg: bw)
    }

    var body: some View {
        Form {
            Section {
                Picker("Exercise", selection: $exerciseId) {
                    ForEach(catalog.exercises) { e in
                        Text(e.name).tag(e.id)
                    }
                }
                HStack {
                    Text(weightLabel)
                    Spacer()
                    ValueField(value: weightKg.map { unit.fromKg($0) },
                               hint: entry?.weightInputMode == .bodyweightPlusAdded ? "0" : "60",
                               label: weightLabel,
                               format: { Format.number($0, maxDecimals: 2) },
                               parse: Format.parseNumber) { v in
                        weightKg = v.map { unit.toKg($0) }
                    }
                }
                Stepper(value: $reps, in: 1...30) {
                    LabeledContent("Reps", value: "\(reps)")
                }
                Picker("Reps in reserve", selection: $rir) {
                    ForEach(0...5, id: \.self) { Text("\($0)").tag($0) }
                }
                HStack {
                    Text("Body weight (\(unit.rawValue))")
                    Spacer()
                    ValueField(value: bodyweightKg.map { unit.fromKg($0) }, hint: unit == .kg ? "80" : "175",
                               label: String(localized: "Body weight"),
                               format: { Format.number($0, maxDecimals: 1) }, parse: Format.parseNumber) { v in
                        bodyweightKg = v.flatMap { $0 > 0 ? unit.toKg($0) : nil }
                    }
                }
            } footer: {
                Text(modeHint)
            }

            Section {
                if let sim = simulation, let entry {
                    HStack(spacing: Space.md) {
                        RankBadge(rank: sim.rank, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sim.rank?.label ?? String(localized: "Unranked"))
                                .font(TypeScale.lg)
                                .foregroundStyle(sim.rank?.tier.mainColor ?? Palette.textMuted)
                            Text("Score \(Int(sim.score.rounded()))")
                                .font(TypeScale.sm)
                                .foregroundStyle(Palette.textMuted)
                        }
                    }
                    .padding(.vertical, Space.xxs)
                    LabeledContent("Load", value: Format.weight(sim.load, unit: unit))
                    LabeledContent("Estimated 1RM", value: Format.weight(sim.e1RM, unit: unit))
                    LabeledContent("1RM ÷ body weight", value: Format.number(sim.ratio, maxDecimals: 2))
                    if let rank = sim.rank, let target = StrengthEngine.nextDivisionScore(after: rank),
                       let bw = bodyweightKg,
                       let need = StrengthEngine.weightNeeded(for: target, entry: entry, reps: reps, rir: Double(rir), bodyweightKg: bw),
                       let next = StrengthEngine.rank(score: target + 0.001) {
                        LabeledContent(String(localized: "Next: \(next.title)"),
                                       value: "\(Format.weight(need, unit: unit)) × \(reps)")
                    }
                } else {
                    Text("Enter a weight and your body weight.")
                        .foregroundStyle(Palette.textMuted)
                }
            } header: {
                Text("Result")
            } footer: {
                Text("Nothing is saved. Male strength standards.")
            }
        }
        .scrollContentBackground(.hidden)
        .tint(RankColors.accent)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            bodyweightKg = try? session.db.latestBodyWeightKg()
        }
        .onChange(of: exerciseId) { _, _ in weightKg = nil }
    }

    private var weightLabel: String {
        switch entry?.weightInputMode ?? .total {
        case .total: return String(localized: "Weight (\(unit.label))")
        case .perHand: return String(localized: "Weight per hand (\(unit.label))")
        case .unilateral: return String(localized: "Weight per side (\(unit.label))")
        case .bodyweightPlusAdded: return String(localized: "Added weight (\(unit.label))")
        }
    }

    private var modeHint: String {
        switch entry?.weightInputMode ?? .total {
        case .total: return String(localized: "Type the whole load.")
        case .perHand: return String(localized: "Type one dumbbell or one handle: the load counts both.")
        case .unilateral: return String(localized: "Type the weight of one side.")
        case .bodyweightPlusAdded: return String(localized: "0 = body weight only, negative = assisted.")
        }
    }
}
