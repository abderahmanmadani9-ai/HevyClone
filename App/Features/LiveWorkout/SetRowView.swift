import SwiftUI

/// One set in the live workout (S06 set row, S07 set type menu).
/// Text fields hold what is typed; the model is updated on every change.
struct SetRowView: View {
    let set: WorkoutSet
    let number: Int
    let exerciseType: ExerciseType
    /// Same set last time (for the PREVIOUS column).
    let previous: WorkoutSet?
    /// What an empty field shows as a hint and uses when ticked.
    let suggestion: WorkoutSet?
    let weightUnit: WeightUnit
    let distanceUnit: DistanceUnit
    let onChange: (WorkoutSet) -> Void
    let onToggle: () -> Void
    let onType: (SetType) -> Void
    let onDelete: () -> Void
    /// Records this set broke (live workout), shown as a trophy on the tick.
    var records: [RecordKind] = []

    @State private var weightText = ""
    @State private var repsText = ""
    @State private var distanceText = ""
    @State private var durationText = ""

    var body: some View {
        HStack(spacing: Space.xxs) {
            typeMenu
            previousButton
            ForEach(exerciseType.fields, id: \.self) { field in
                input(for: field)
            }
            Button(action: onToggle) {
                SetCheckbox(isOn: set.completed)
                    .overlay(alignment: .topTrailing) {
                        if !records.isEmpty {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Palette.record)
                                .offset(x: -2, y: 4)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.completed ? "Set \(number) done. Untick" : "Complete set \(number)")
            .accessibilityValue(records.isEmpty ? "" : "New record: \(records.map(\.title).joined(separator: ", "))")
        }
        .frame(minHeight: Layout.setRowHeight)
        .background(
            RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                .fill(set.completed ? Palette.successSubtle : Color.clear)
        )
        .animation(.snappy(duration: 0.2), value: set.completed)
        .onAppear { syncTexts(from: set, force: true) }
        .onChange(of: set) { _, new in syncTexts(from: new, force: false) }
        .onChange(of: weightText) { _, text in
            // Text that is just the stored value, rounded for display, is not a new value.
            if let kg = set.weightKg, text == formatWeight(kg) { return }
            write { $0.weightKg = parseWeight(text) }
        }
        .onChange(of: repsText) { _, text in write { $0.reps = Format.parseInt(text) } }
        .onChange(of: distanceText) { _, text in
            if let m = set.distanceM, text == formatDistance(m) { return }
            write { $0.distanceM = parseDistance(text) }
        }
        .onChange(of: durationText) { _, text in write { $0.durationS = Format.parseDuration(text) } }
    }

    // MARK: Parts

    private var typeMenu: some View {
        Menu {
            ForEach(SetType.allCases, id: \.self) { type in
                Button {
                    onType(type)
                } label: {
                    if type == set.type {
                        Label(type.menuTitle, systemImage: "checkmark")
                    } else {
                        Text(type.menuTitle)
                    }
                }
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Remove set", systemImage: "trash")
            }
        } label: {
            SetTypeChip(type: set.type, number: number)
        }
        .accessibilityHint("Change the set type or remove the set")
    }

    private var previousButton: some View {
        Button {
            guard let previous else { return }
            var s = set
            s.copyValues(from: previous)
            onChange(s)
        } label: {
            Text(previous.map(label(for:)) ?? "—")
                .font(TypeScale.sm)
                .foregroundStyle(Palette.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: Layout.tapTargetMin)
        }
        .buttonStyle(.plain)
        .disabled(previous == nil)
        .accessibilityLabel(previous.map { "Use previous: \(label(for: $0))" } ?? "No previous set")
    }

    @ViewBuilder
    private func input(for field: SetField) -> some View {
        switch field {
        case .weight:
            numberField($weightText, hint: suggestion?.weightKg.map(formatWeight) ?? "", width: Layout.setColWeight,
                        keyboard: .decimalPad, label: "Weight in \(weightUnit.label)")
        case .reps:
            numberField($repsText, hint: suggestion?.reps.map { String($0) } ?? "", width: Layout.setColReps,
                        keyboard: .numberPad, label: "Reps")
        case .distance:
            numberField($distanceText, hint: suggestion?.distanceM.map(formatDistance) ?? "", width: Layout.setColWeight,
                        keyboard: .decimalPad, label: "Distance in \(distanceLabel)")
        case .duration:
            numberField($durationText, hint: suggestion?.durationS.map(Format.duration) ?? "", width: Layout.setColWeight,
                        keyboard: .numbersAndPunctuation, label: "Time, minutes and seconds")
        }
    }

    private func numberField(_ text: Binding<String>, hint: String, width: CGFloat,
                             keyboard: UIKeyboardType, label: String) -> some View {
        TextField("", text: text, prompt: Text(hint).foregroundColor(Palette.textMuted))
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(TypeScale.numeric)
            .foregroundStyle(Palette.text)
            .frame(width: width, height: Layout.fieldHeight)
            .background(set.completed ? Color.clear : Palette.surface2,
                        in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            .accessibilityLabel(label)
    }

    // MARK: Units

    private var distanceLabel: String { exerciseType.usesLongDistance ? distanceUnit.label : "m" }

    private func formatWeight(_ kg: Double) -> String {
        Format.number(weightUnit.fromKg(abs(kg)))
    }

    private func parseWeight(_ text: String) -> Double? {
        guard let v = Format.parseNumber(text) else { return nil }
        let kg = weightUnit.toKg(abs(v))
        return exerciseType.isAssisted ? -kg : kg
    }

    private func formatDistance(_ metres: Double) -> String {
        exerciseType.usesLongDistance ? Format.number(distanceUnit.fromMetres(metres)) : Format.number(metres, maxDecimals: 0)
    }

    private func parseDistance(_ text: String) -> Double? {
        guard let v = Format.parseNumber(text), v >= 0 else { return nil }
        return exerciseType.usesLongDistance ? distanceUnit.toMetres(v) : v
    }

    /// "100 × 5", "12", "1:30", "2.5 km · 12:30" in the user's units.
    private func label(for s: WorkoutSet) -> String {
        let w = s.weightKg.map { (exerciseType.isAssisted ? "−" : "") + formatWeight($0) }
        let r = s.reps.map { String($0) }
        let d = s.distanceM.map { "\(formatDistance($0)) \(distanceLabel)" }
        let t = s.durationS.map(Format.duration)
        switch exerciseType {
        case .weightReps, .bodyweightAssistedReps: return [w, r].compactMap { $0 }.joined(separator: " × ")
        case .repsOnly, .bodyweightReps: return r ?? "—"
        case .duration: return t ?? "—"
        case .weightDuration: return [w, t].compactMap { $0 }.joined(separator: " × ")
        case .distanceDuration: return [d, t].compactMap { $0 }.joined(separator: " · ")
        case .shortDistanceWeight: return [w, d].compactMap { $0 }.joined(separator: " × ")
        }
    }

    // MARK: Sync between typed text and the model

    private func write(_ change: (inout WorkoutSet) -> Void) {
        var s = set
        change(&s)
        if s != set { onChange(s) }
    }

    /// Puts model values into the fields. Unless forced, a field is only overwritten when the
    /// model has a value that differs from what the text means (e.g. a tick filled it from last
    /// time), so half-typed input like "1:" is never wiped.
    private func syncTexts(from s: WorkoutSet, force: Bool) {
        func sync<T: Equatable>(_ text: inout String, _ value: T?, parse: (String) -> T?, format: (T) -> String) {
            if force {
                text = value.map(format) ?? ""
            } else if let value, parse(text) != value {
                text = format(value)
            }
        }
        sync(&weightText, s.weightKg, parse: parseWeight, format: formatWeight)
        sync(&repsText, s.reps, parse: Format.parseInt, format: { String($0) })
        sync(&distanceText, s.distanceM, parse: parseDistance, format: formatDistance)
        sync(&durationText, s.durationS, parse: Format.parseDuration, format: Format.duration)
    }
}
