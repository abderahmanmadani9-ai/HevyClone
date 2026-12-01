import SwiftUI

/// One exercise in the live workout (S06 exercise card, S08 options menu, S11 rest picker).
struct ExerciseCardView: View {
    @Environment(WorkoutSession.self) private var session
    let exercise: WorkoutExerciseBundle
    let index: Int
    let count: Int
    let onReplace: () -> Void
    /// Opens the exercise's progress and records (S19).
    var onShowDetail: () -> Void = {}
    /// Opens the drag-to-reorder sheet for all exercises.
    var onReorder: () -> Void = {}

    @State private var notes = ""
    @State private var showPlates = false
    @State private var showWarmups = false
    @State private var showPreview = false

    private var type: ExerciseType { exercise.template.type }
    private var showsRPE: Bool { session.settings.rpeEnabled && type.fields.contains(.reps) }
    private var group: Int? { exercise.item.supersetGroup }
    private var usesWeight: Bool { type.fields.contains(.weight) && !type.isAssisted }

    private static let restChoices: [Int] = [0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let group {
                Label("Superset", systemImage: "link")
                    .font(TypeScale.xs)
                    .foregroundStyle(Palette.superset[group % Palette.superset.count])
            }
            header
            if let pinned = exercise.template.pinnedNote, !pinned.isEmpty {
                Label(pinned, systemImage: "pin.fill")
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.record)
            }
            TextField("Add a note", text: $notes, axis: .vertical)
                .font(TypeScale.sm)
                .foregroundStyle(Palette.text)
                .lineLimit(1...4)
            restMenu
            if let s = session.overloadSuggestion(for: exercise) {
                Button { session.applySuggestion(s, to: exercise.id) } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: { if case .deload = s.reason { return "arrow.down.circle.fill" }; return s.increased ? "arrow.up.circle.fill" : "plus.circle.fill" }())
                        Text(headline(s))
                            .font(TypeScale.sm.weight(.semibold))
                        Spacer()
                        Text("Fill").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                    }
                    .foregroundStyle(tint(for: s.reason))
                    .padding(.horizontal, Space.sm)
                    .frame(minHeight: Layout.controlSm)
                    .background(Palette.successSubtle, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Fills the empty sets with this weight and reps")
                Text(reasonText(s.reason))
                    .font(TypeScale.xs)
                    .foregroundStyle(Palette.textMuted)
            }
            columnHeader
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { _, set in
                SetRowView(
                    set: set,
                    number: workingNumber(of: set),
                    exerciseType: exercise.template.type,
                    previous: session.previousMatch(for: set, in: exercise),
                    suggestion: session.suggestion(for: set, in: exercise),
                    weightUnit: session.settings.weightUnit,
                    distanceUnit: session.settings.distanceUnit,
                    onChange: { session.updateSet($0) },
                    onToggle: { session.toggleSet(set.id) },
                    onType: { session.setType($0, for: set.id) },
                    onDelete: { session.deleteSet(set.id) },
                    records: session.liveRecords[set.id] ?? [],
                    showsRPE: showsRPE,
                    inlineTimer: session.settings.inlineTimer && !session.isEditing,
                    onMove: { session.moveSet(set.id, by: $0) },
                    signedWeight: exercise.template.weightInputMode == .bodyweightPlusAdded)
            }
            Button {
                session.addSet(to: exercise.id)
            } label: {
                Label("Add set", systemImage: "plus")
            }
            .buttonStyle(.app(.tinted, size: .md, fullWidth: true))
        }
        .card()
        .overlay(alignment: .leading) {
            if let group {
                RoundedRectangle(cornerRadius: Layout.stripeWidth / 2)
                    .fill(Palette.superset[group % Palette.superset.count])
                    .frame(width: Layout.stripeWidth)
                    .padding(.vertical, Space.sm)
                    .accessibilityHidden(true)
            }
        }
        .sheet(isPresented: $showPlates) {
            PlateCalculatorView(startKg: suggestedWeightKg).environment(session)
        }
        .sheet(isPresented: $showWarmups) {
            WarmupCalculatorView(exercise: exercise, startKg: suggestedWeightKg).environment(session)
        }
        .sheet(isPresented: $showPreview) {
            ExercisePreviewSheet(template: exercise.template)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onAppear { notes = exercise.item.notes ?? "" }
        .onChange(of: notes) { _, text in session.setNotes(text, for: exercise.id) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Space.sm) {
            Button { showPreview = true } label: {
                ExerciseMediaFrame(template: exercise.template, size: 36, cornerRadius: 8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Preview \(exercise.template.title)")
            Button(action: onShowDetail) {
                Text(exercise.template.title)
                    .font(TypeScale.label)
                    .foregroundStyle(Palette.accentText)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Shows progress and records for this exercise")
            Spacer()
            Menu {
                Button("Replace exercise", systemImage: "arrow.left.arrow.right", action: onReplace)
                Button("Reorder exercises", systemImage: "arrow.up.arrow.down", action: onReorder)
                Button("Move up", systemImage: "arrow.up") { session.moveExercise(exercise.id, by: -1) }
                    .disabled(index == 0)
                Button("Move down", systemImage: "arrow.down") { session.moveExercise(exercise.id, by: 1) }
                    .disabled(index >= count - 1)
                let others = (session.bundle?.exercises ?? []).filter { $0.id != exercise.id }
                if !others.isEmpty {
                    Menu {
                        ForEach(others) { other in
                            Button(other.template.title) { session.joinSuperset(exercise.id, with: other.id) }
                        }
                    } label: {
                        Label(group == nil ? "Superset with…" : "Add to superset with…", systemImage: "link")
                    }
                }
                if group != nil {
                    Button("Remove from superset", systemImage: "link.badge.plus") { session.leaveSuperset(exercise.id) }
                }
                if usesWeight && session.settings.warmupCalculatorEnabled && !session.isEditing {
                    Button("Add warm-up sets", systemImage: "flame") { showWarmups = true }
                }
                if usesWeight && session.settings.plateCalculatorEnabled && exercise.template.equipment == .barbell {
                    Button("Plate calculator", systemImage: "circle.grid.2x1") { showPlates = true }
                }
                Divider()
                Button(role: .destructive) {
                    session.removeExercise(exercise.id)
                } label: {
                    Label("Remove exercise", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(TypeScale.label)
                    .foregroundStyle(Palette.textMuted)
                    .frame(width: Layout.tapTargetMin, height: Layout.tapTargetMin)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Options for \(exercise.template.title)")
        }
    }

    private var restMenu: some View {
        Menu {
            ForEach(Self.restChoices, id: \.self) { seconds in
                Button(seconds == 0 ? "Off" : Format.duration(seconds)) {
                    session.setRest(seconds, for: exercise.id)
                }
            }
        } label: {
            Label(Format.restLabel(exercise.item.restSeconds), systemImage: "timer")
                .font(TypeScale.sm)
                .foregroundStyle(Palette.accentText)
        }
        .accessibilityHint("Choose the rest time after each set")
    }

    private var columnHeader: some View {
        HStack(spacing: Space.xxs) {
            headerText("SET").frame(width: Layout.setColSet)
            headerText("PREVIOUS").frame(maxWidth: .infinity)
            ForEach(exercise.template.type.fields, id: \.self) { field in
                headerText(title(for: field))
                    .frame(width: field == .reps ? Layout.setColReps : Layout.setColWeight)
            }
            if session.settings.inlineTimer && !session.isEditing && type.fields.contains(.duration) {
                Color.clear.frame(width: Layout.setColRpe, height: 1)
            }
            if showsRPE {
                headerText("RPE").frame(width: Layout.setColRpe)
            }
            Image(systemName: "checkmark")
                .font(TypeScale.xs)
                .foregroundStyle(Palette.textMuted)
                .frame(width: Layout.setColCheck)
                .accessibilityHidden(true)
        }
        .accessibilityHidden(true)
    }

    private func headerText(_ text: String) -> some View {
        Text(text).font(TypeScale.xs).foregroundStyle(Palette.textMuted).lineLimit(1)
    }

    private func title(for field: SetField) -> String {
        switch field {
        case .weight:
            let unit = session.settings.weightUnit.label.uppercased()
            switch exercise.template.weightInputMode {
            case .bodyweightPlusAdded: return "+\(unit)"
            case .perHand: return String(localized: "\(unit)/HAND")
            case .unilateral: return String(localized: "\(unit)/SIDE")
            case .total: return exercise.template.type.isAssisted ? "−\(unit)" : unit
            }
        case .reps: return "REPS"
        case .distance:
            return exercise.template.type.usesLongDistance ? session.settings.distanceUnit.label.uppercased() : "M"
        case .duration: return "TIME"
        }
    }

    private func headline(_ s: Overload.Suggestion) -> String {
        let w = Format.weight(s.weightKg, unit: session.settings.weightUnit)
        switch s.reason {
        case .deload: return String(localized: "Lighter week: \(w) × \(s.reps)")
        case .stalled: return String(localized: "Small jump: \(w) × \(s.reps)")
        case .topOfRange: return String(localized: "Go heavier: \(w) × \(s.reps)")
        case .progressing: return String(localized: "Add a rep: \(w) × \(s.reps)")
        }
    }

    private func tint(for reason: Overload.Reason) -> Color {
        switch reason {
        case .deload: return Palette.warning
        default: return Palette.success
        }
    }

    private func reasonText(_ reason: Overload.Reason) -> String {
        switch reason {
        case .topOfRange: return String(localized: "All sets hit the top of the range: time to add weight.")
        case .progressing: return String(localized: "You're progressing: one more rep than last time.")
        case .stalled(let n): return String(localized: "Same level for \(n) sessions: a small jump to restart progress.")
        case .deload(let n): return String(localized: "No progress for \(n) sessions: a lighter week (−10 %) to rebuild.")
        }
    }

    /// Weight to start the calculators with: the first working set with a value, else last time's.
    private var suggestedWeightKg: Double? {
        let working = exercise.sets.filter { $0.type != .warmup }
        return working.compactMap(\.weightKg).first
            ?? exercise.previous.filter { $0.type != .warmup }.compactMap(\.weightKg).max()
    }

    /// Working sets are numbered 1, 2, 3... Warm-ups don't take a number.
    private func workingNumber(of set: WorkoutSet) -> Int {
        var n = 0
        for s in exercise.sets {
            if s.type != .warmup { n += 1 }
            if s.id == set.id { break }
        }
        return max(n, 1)
    }
}
