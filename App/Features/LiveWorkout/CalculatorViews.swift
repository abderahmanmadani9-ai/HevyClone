import SwiftUI

/// Plate and bar options per unit, as shown to the user.
enum PlateOptions {
    static func plates(_ unit: WeightUnit) -> [Double] {
        unit == .kg ? [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5] : [45, 35, 25, 10, 5, 2.5]
    }
    static func bars(_ unit: WeightUnit) -> [Double] {
        unit == .kg ? [20, 15, 10, 7] : [45, 35, 25, 15]
    }
    /// Rounds a converted value so 20.4117 kg shows as 45 lb again.
    static func clean(_ v: Double) -> Double { (v * 100).rounded() / 100 }
}

/// S12: which plates to load on each side of the bar.
struct PlateCalculatorView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let startKg: Double?

    @State private var target: Double?
    @State private var loaded = false

    private var unit: WeightUnit { session.settings.weightUnit }
    private var bar: Double { PlateOptions.clean(unit.fromKg(session.settings.barWeightKg)) }
    private var selected: [Double] { session.settings.plates.map { PlateOptions.clean(unit.fromKg($0)) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.cardGap) {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        SectionHeader(title: "Target weight")
                        HStack {
                            ValueField(value: target, hint: Format.number(bar), width: Layout.setColWeight * 1.5,
                                       label: "Target weight in \(unit.label)",
                                       format: { Format.number($0) }, parse: Format.parseNumber, onChange: { target = $0 })
                            Text(unit.label).font(TypeScale.label).foregroundStyle(Palette.textMuted)
                        }
                        SectionHeader(title: "Bar")
                        Picker("Bar", selection: Binding(get: { bar }, set: { saveBar($0) })) {
                            ForEach(PlateOptions.bars(unit), id: \.self) { Text("\(Format.number($0)) \(unit.label)").tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    .card()

                    result.card()

                    VStack(alignment: .leading, spacing: Space.sm) {
                        SectionHeader(title: "Plates you have")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: Space.xs) {
                            ForEach(PlateOptions.plates(unit), id: \.self) { p in
                                let on = selected.contains { abs($0 - p) < 0.01 }
                                Button { toggle(p) } label: {
                                    FilterChip(title: Format.number(p), isSelected: on)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(Format.number(p)) \(unit.label) plates")
                            }
                        }
                    }
                    .card()
                }
                .padding(Layout.screenMargin)
            }
            .screenBackground()
            .navigationTitle("Plate calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                target = startKg.map { PlateOptions.clean(unit.fromKg($0)) }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var result: some View {
        if let target, target > 0 {
            let r = PlateMath.load(target: target, bar: bar, available: selected)
            VStack(alignment: .leading, spacing: Space.sm) {
                SectionHeader(title: "Each side")
                if target < bar {
                    Text("That's less than the bar (\(Format.number(bar)) \(unit.label)).")
                        .font(TypeScale.sm).foregroundStyle(Palette.warning)
                } else if r.perSide.isEmpty {
                    Text("Just the bar.").font(TypeScale.base).foregroundStyle(Palette.text)
                } else {
                    diagram(r.perSide)
                    Text(r.perSide.map { Format.number($0) }.joined(separator: " + ") + " \(unit.label)")
                        .font(TypeScale.label)
                        .foregroundStyle(Palette.text)
                }
                if !r.isExact && target >= bar {
                    Text("Closest you can load: \(Format.number(r.total)) \(unit.label)")
                        .font(TypeScale.sm).foregroundStyle(Palette.warning)
                } else {
                    Text("Total \(Format.number(r.total)) \(unit.label)")
                        .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("Type the weight you want on the bar.")
                .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
        }
    }

    /// The bar end drawn with its plates, heavier plates taller.
    private func diagram(_ plates: [Double]) -> some View {
        let heaviest = PlateOptions.plates(unit).first ?? 25
        return HStack(alignment: .center, spacing: 2) {
            Rectangle().fill(Palette.textMuted).frame(width: 28, height: 8)
            ForEach(Array(plates.enumerated()), id: \.offset) { i, p in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Palette.superset[i % Palette.superset.count])
                    .frame(width: 14, height: 30 + 70 * CGFloat(p / heaviest))
            }
            Rectangle().fill(Palette.textMuted).frame(width: 16, height: 8)
        }
        .frame(height: 110)
        .accessibilityHidden(true)
    }

    private func toggle(_ plate: Double) {
        var current = selected
        if let i = current.firstIndex(where: { abs($0 - plate) < 0.01 }) { current.remove(at: i) } else { current.append(plate) }
        var s = session.settings
        s.plates = current.map { unit.toKg($0) }
        session.updateSettings(s)
    }

    private func saveBar(_ value: Double) {
        var s = session.settings
        s.barWeightKg = unit.toKg(value)
        session.updateSettings(s)
    }
}

/// S13: warm-up sets worked out from the working weight, inserted at the top of the exercise.
struct WarmupCalculatorView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let exercise: WorkoutExerciseBundle
    let startKg: Double?

    @State private var working: Double?
    @State private var steps: [WarmupStep] = []
    @State private var loaded = false

    private var unit: WeightUnit { session.settings.weightUnit }
    private var isBarbell: Bool { exercise.template.equipment == .barbell }

    private var rounding: Double {
        switch (unit, exercise.template.equipment) {
        case (.kg, .dumbbell): return session.settings.dumbbellRoundingKg
        case (.kg, _): return session.settings.plateRoundingKg
        case (.lbs, _): return 5
        }
    }

    private var minimum: Double { isBarbell ? PlateOptions.clean(unit.fromKg(session.settings.barWeightKg)) : 0 }

    private var preview: [WarmupMath.WarmupSet] {
        WarmupMath.sets(working: working ?? 0, steps: steps, step: rounding, minimum: minimum)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.cardGap) {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        SectionHeader(title: "Working weight")
                        HStack {
                            ValueField(value: working, hint: "100", width: Layout.setColWeight * 1.5,
                                       label: "Working weight in \(unit.label)",
                                       format: { Format.number($0) }, parse: Format.parseNumber, onChange: { working = $0 })
                            Text(unit.label).font(TypeScale.label).foregroundStyle(Palette.textMuted)
                        }
                        Text(isBarbell
                             ? LocalizedStringKey("Weights are rounded to \(Format.number(rounding)) \(unit.label), never under the empty bar.")
                             : LocalizedStringKey("Weights are rounded to \(Format.number(rounding)) \(unit.label)."))
                            .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: Space.xs) {
                        SectionHeader(title: "Steps")
                        ForEach(steps.indices, id: \.self) { i in
                            HStack(spacing: Space.xs) {
                                ValueField.integer(Int(steps[i].percent), width: Layout.setColReps, label: "Percent of working weight") {
                                    if let v = $0 { steps[i].percent = Double(v) }
                                }
                                Text("%  ×").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                                ValueField.integer(steps[i].reps, width: Layout.setColReps, label: "Reps") {
                                    if let v = $0 { steps[i].reps = v }
                                }
                                Spacer()
                                Button { steps.remove(at: i) } label: {
                                    Image(systemName: "minus.circle").foregroundStyle(Palette.danger)
                                        .frame(width: Layout.tapTargetMin, height: Layout.tapTargetMin)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove step")
                            }
                        }
                        HStack {
                            Button("Add step", systemImage: "plus") {
                                let last = steps.last?.percent ?? 30
                                steps.append(WarmupStep(percent: min(95, last + 15), reps: 3))
                            }
                            .buttonStyle(.app(.tinted, size: .sm))
                            Spacer()
                            Button("Reset to default") {
                                var d = AppSettings.defaults
                                d.warmupFormula = AppSettings.defaultWarmupFormula
                                steps = d.warmupSteps
                            }
                            .buttonStyle(.app(.ghost, size: .sm))
                        }
                    }
                    .card()

                    VStack(alignment: .leading, spacing: Space.xs) {
                        SectionHeader(title: "Warm-up sets")
                        if preview.isEmpty {
                            Text("Type the working weight to see them.")
                                .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                        }
                        ForEach(Array(preview.enumerated()), id: \.offset) { _, s in
                            HStack {
                                SetTypeChip(type: .warmup, number: 0)
                                Text("\(Format.number(s.weight)) \(unit.label) × \(s.reps)")
                                    .font(TypeScale.numeric).foregroundStyle(Palette.text)
                            }
                        }
                    }
                    .card()
                }
                .padding(Layout.screenMargin)
            }
            .screenBackground()
            .navigationTitle("Warm-up sets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Insert") {
                        let sets = preview.map { WarmupMath.WarmupSet(weight: unit.toKg($0.weight), reps: $0.reps) }
                        session.insertWarmups(sets, into: exercise.id, steps: steps)
                        dismiss()
                    }
                    .bold()
                    .disabled(preview.isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                steps = session.settings.warmupSteps
                working = startKg.map { PlateOptions.clean(unit.fromKg($0)) }
            }
        }
    }
}
