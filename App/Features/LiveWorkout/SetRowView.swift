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
    /// Shows the RPE column (setting on, and the exercise has reps).
    var showsRPE: Bool = false
    /// Shows a start/stop button next to the time field.
    var inlineTimer: Bool = false
    /// Moves the set up (-1) or down (+1).
    var onMove: (Int) -> Void = { _ in }
    /// Body weight + added load: the weight keeps its sign as typed (+ added, − assisted, 0 = body weight).
    var signedWeight: Bool = false

    /// Assisted exercises (not body weight + added load): the typed weight is help, stored negative.
    private var assisted: Bool { exerciseType.isAssisted && !signedWeight }

    @State private var swipe: CGFloat = 0
    private let deleteWidth: CGFloat = 80

    @State private var timerStart: Date?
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
            if inlineTimer && exerciseType.fields.contains(.duration) && !set.completed {
                timerButton
            }
            if showsRPE {
                rpeMenu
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
        .offset(x: swipe)
        .background(alignment: .trailing) {
            if swipe < 0 {
                Button(role: .destructive) {
                    withAnimation(.snappy) { swipe = 0 }
                    onDelete()
                } label: {
                    Label("Delete", systemImage: "trash")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Palette.onDanger)
                        .frame(width: deleteWidth, height: Layout.setRowHeight)
                        .background(Palette.danger, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                }
                .accessibilityLabel("Delete set \(number)")
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onChanged { g in
                    guard abs(g.translation.width) > abs(g.translation.height) * 1.5 else { return }
                    swipe = min(0, max(-deleteWidth * 1.4, g.translation.width + (swipe <= -deleteWidth ? -deleteWidth : 0)))
                }
                .onEnded { g in
                    withAnimation(.snappy) {
                        swipe = (g.translation.width < -deleteWidth / 2 && abs(g.translation.width) > abs(g.translation.height)) ? -deleteWidth : 0
                    }
                })
        .accessibilityAction(named: "Delete set") { onDelete() }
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

    private static let rpeValues: [Double] = [6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10]

    private var rpeMenu: some View {
        Menu {
            Button("No RPE") { write { $0.rpe = nil } }
            ForEach(Self.rpeValues, id: \.self) { v in
                Button(rpeLabel(v)) { write { $0.rpe = v } }
            }
        } label: {
            Text(set.rpe.map { Format.number($0, maxDecimals: 1) } ?? "–")
                .font(TypeScale.numeric)
                .foregroundStyle(set.rpe == nil ? Palette.textMuted : Palette.text)
                .frame(width: Layout.setColRpe, height: Layout.fieldHeight)
                .background(set.completed ? Color.clear : Palette.surface2,
                            in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
        .accessibilityLabel("RPE, effort from 6 to 10")
        .accessibilityValue(set.rpe.map { Format.number($0, maxDecimals: 1) } ?? "none")
    }

    private func rpeLabel(_ v: Double) -> String {
        switch v {
        case 10: return "10 · max effort"
        case 9.5: return "9.5 · maybe 1 more"
        case 9: return "9 · 1 rep left"
        case 8.5: return "8.5 · 1 or 2 left"
        case 8: return "8 · 2 reps left"
        case 7: return "7 · 3 reps left"
        default: return Format.number(v, maxDecimals: 1)
        }
    }

    /// Counts up while you hold a position, then writes the time into the field.
    private var timerButton: some View {
        Button {
            if let start = timerStart {
                let elapsed = max(1, Int(Date().timeIntervalSince(start).rounded()))
                durationText = Format.duration(elapsed)
                timerStart = nil
            } else {
                timerStart = Date()
            }
        } label: {
            Group {
                if let start = timerStart {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(Format.duration(Int(context.date.timeIntervalSince(start))))
                            .font(TypeScale.xs.monospacedDigit())
                            .foregroundStyle(Palette.onAccent)
                    }
                    .frame(width: Layout.setColRpe, height: Layout.fieldHeight)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                } else {
                    Image(systemName: "play.fill")
                        .foregroundStyle(Palette.accentText)
                        .frame(width: Layout.setColRpe, height: Layout.fieldHeight)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(timerStart == nil ? "Start timer" : "Stop timer and keep the time")
    }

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
            Button("Move up", systemImage: "arrow.up") { onMove(-1) }
            Button("Move down", systemImage: "arrow.down") { onMove(1) }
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
                        keyboard: signedWeight ? .numbersAndPunctuation : .decimalPad,
                        label: signedWeight ? "Added weight in \(weightUnit.label)" : "Weight in \(weightUnit.label)")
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
        Format.number(weightUnit.fromKg(signedWeight ? kg : abs(kg)))
    }

    private func parseWeight(_ text: String) -> Double? {
        guard let v = Format.parseNumber(text) else { return nil }
        if signedWeight { return weightUnit.toKg(v) }
        let kg = weightUnit.toKg(abs(v))
        return assisted ? -kg : kg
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
        let w = s.weightKg.map { kg -> String in
            if signedWeight { return (kg > 0 ? "+" : kg < 0 ? "−" : "") + Format.number(weightUnit.fromKg(abs(kg))) }
            return (assisted ? "−" : "") + formatWeight(kg)
        }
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
