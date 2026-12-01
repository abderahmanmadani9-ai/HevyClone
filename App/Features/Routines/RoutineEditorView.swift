import SwiftUI

/// S03: create or edit a routine. Everything stays in memory until Save.
struct RoutineEditorView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let original: RoutineDraft
    var onSaved: () -> Void = {}

    @State private var draft = RoutineDraft()
    @State private var folders: [RoutineFolder] = []
    @State private var loaded = false
    @State private var showPicker = false
    @State private var replacing: String?
    @State private var confirmLeave = false
    @State private var error: String?

    private static let restChoices: [Int] = [0, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.cardGap) {
                    details
                    if draft.exercises.isEmpty {
                        EmptyState(symbol: "dumbbell", title: "No exercises yet",
                                   message: "Add the exercises of this routine, then plan their sets.",
                                   actionTitle: "Add exercises") { showPicker = true }
                            .card()
                    } else {
                        ForEach(draft.exercises) { exercise in
                            if let i = draft.exercises.firstIndex(where: { $0.id == exercise.id }) {
                                exerciseCard(i)
                            }
                        }
                        Button { showPicker = true } label: { Label("Add exercises", systemImage: "plus") }
                            .buttonStyle(.app(.tinted, size: .lg, fullWidth: true))
                    }
                }
                .padding(.horizontal, Layout.screenMargin)
                .padding(.bottom, Space.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle(original.id == nil ? "New routine" : "Edit routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if draft != original { confirmLeave = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).bold().disabled(!draft.isValid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { dismissKeyboard() }
                }
            }
            .confirmationDialog("Leave without saving?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Can't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
        .interactiveDismissDisabled(draft != original)
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(mode: .add) { ids in add(ids) }.environment(session)
        }
        .sheet(item: Binding(get: { replacing.map { TemplateRoute(id: $0) } }, set: { replacing = $0?.id })) { target in
            ExercisePickerView(mode: .replace) { ids in replace(target.id, with: ids.first) }.environment(session)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft = original
            folders = (try? session.db.folders()) ?? []
        }
    }

    // MARK: Parts

    private var details: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            TextField("Routine name, e.g. Push day", text: $draft.title)
                .font(TypeScale.lg)
                .foregroundStyle(Palette.text)
            Divider()
            Picker("Folder", selection: $draft.folderId) {
                Text("No folder").tag(String?.none)
                ForEach(folders) { f in Text(f.title).tag(String?.some(f.id)) }
            }
            .tint(Palette.accent)
            TextField("Notes for this routine", text: $draft.notes, axis: .vertical)
                .font(TypeScale.sm)
                .lineLimit(1...4)
        }
        .card()
    }

    private func exerciseCard(_ i: Int) -> some View {
        let exercise = draft.exercises[i]
        let type = exercise.template.type
        return VStack(alignment: .leading, spacing: Space.xs) {
            if let group = exercise.supersetGroup {
                Label("Superset", systemImage: "link")
                    .font(TypeScale.xs)
                    .foregroundStyle(Palette.superset[group % Palette.superset.count])
            }
            HStack(alignment: .firstTextBaseline) {
                Text(exercise.template.title)
                    .font(TypeScale.label)
                    .foregroundStyle(Palette.accentText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Menu {
                    Button("Replace exercise", systemImage: "arrow.left.arrow.right") { replacing = exercise.id }
                    Button("Move up", systemImage: "arrow.up") { move(i, by: -1) }.disabled(i == 0)
                    Button("Move down", systemImage: "arrow.down") { move(i, by: 1) }.disabled(i == draft.exercises.count - 1)
                    if type.fields.contains(.reps) {
                        Toggle("Use a rep range", isOn: $draft.exercises[i].usesRepRange)
                    }
                    let others = draft.exercises.filter { $0.id != exercise.id }
                    if !others.isEmpty {
                        Menu {
                            ForEach(others) { other in
                                Button(other.template.title) { joinSuperset(exercise.id, with: other.id) }
                            }
                        } label: {
                            Label("Superset with…", systemImage: "link")
                        }
                    }
                    if exercise.supersetGroup != nil {
                        Button("Remove from superset", systemImage: "link.badge.plus") { leaveSuperset(exercise.id) }
                    }
                    Divider()
                    Button(role: .destructive) {
                        draft.exercises.remove(at: i)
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
            TextField("Notes, e.g. seat height 4", text: $draft.exercises[i].notes, axis: .vertical)
                .font(TypeScale.sm)
                .lineLimit(1...3)
            Menu {
                ForEach(Self.restChoices, id: \.self) { s in
                    Button(s == 0 ? "Off" : Format.duration(s)) { draft.exercises[i].restSeconds = s }
                }
            } label: {
                Label(Format.restLabel(exercise.restSeconds ?? session.settings.defaultRestSeconds), systemImage: "timer")
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.accentText)
            }
            columnHeader(exercise)
            ForEach(exercise.sets) { set in
                if let j = draft.exercises[i].sets.firstIndex(where: { $0.id == set.id }) {
                    setRow(i, j)
                }
            }
            Button {
                let last = draft.exercises[i].sets.last
                var new = RoutineDraft.Set()
                if let last { new = last; new.id = newID(); if new.type == .warmup { new.type = .normal } }
                draft.exercises[i].sets.append(new)
            } label: {
                Label("Add set", systemImage: "plus")
            }
            .buttonStyle(.app(.tinted, size: .md, fullWidth: true))
        }
        .card()
    }

    private func columnHeader(_ exercise: RoutineDraft.Exercise) -> some View {
        HStack(spacing: Space.xxs) {
            label("SET").frame(width: Layout.setColSet)
            Spacer(minLength: 0)
            ForEach(exercise.template.type.fields, id: \.self) { field in
                label(title(field, exercise)).frame(width: width(field, exercise))
            }
            Color.clear.frame(width: Layout.setColCheck, height: 1)
        }
        .accessibilityHidden(true)
    }

    private func setRow(_ i: Int, _ j: Int) -> some View {
        let exercise = draft.exercises[i]
        let set = exercise.sets[j]
        let unit = session.settings.weightUnit
        let type = exercise.template.type
        let signed = exercise.template.weightInputMode == .bodyweightPlusAdded
        return HStack(spacing: Space.xxs) {
            Menu {
                ForEach(SetType.allCases, id: \.self) { t in
                    Button(t.menuTitle) { draft.exercises[i].sets[j].type = t }
                }
            } label: {
                SetTypeChip(type: set.type, number: number(of: j, in: exercise))
            }
            Spacer(minLength: 0)
            ForEach(type.fields, id: \.self) { field in
                switch field {
                case .weight:
                    ValueField(value: set.weightKg.map { unit.fromKg(signed ? $0 : abs($0)) },
                               keyboard: signed ? .numbersAndPunctuation : .decimalPad,
                               label: "Weight in \(unit.label)",
                               format: { Format.number($0) },
                               parse: { Format.parseNumber($0).map { signed ? $0 : Swift.abs($0) } },
                               onChange: { v in
                                   let kg = v.map { unit.toKg($0) }
                                   draft.exercises[i].sets[j].weightKg = type.isAssisted && !signed ? kg.map { -$0 } : kg
                               })
                case .reps:
                    if exercise.usesRepRange {
                        HStack(spacing: 2) {
                            ValueField.integer(set.repLow, hint: "8", width: Layout.setColReps * 0.8, label: "Lowest reps") {
                                draft.exercises[i].sets[j].repLow = $0
                            }
                            Text("–").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                            ValueField.integer(set.repHigh, hint: "12", width: Layout.setColReps * 0.8, label: "Highest reps") {
                                draft.exercises[i].sets[j].repHigh = $0
                            }
                        }
                    } else {
                        ValueField.integer(set.reps, label: "Reps") { draft.exercises[i].sets[j].reps = $0 }
                    }
                case .distance:
                    ValueField(value: set.distanceM.map { distanceValue($0, type) }, label: "Distance",
                               format: { Format.number($0) }, parse: { Format.parseNumber($0) },
                               onChange: { v in draft.exercises[i].sets[j].distanceM = v.map { metres($0, type) } })
                case .duration:
                    ValueField.duration(set.durationS, hint: "0:30", label: "Time") { draft.exercises[i].sets[j].durationS = $0 }
                }
            }
            Button {
                draft.exercises[i].sets.remove(at: j)
            } label: {
                Image(systemName: "minus.circle")
                    .foregroundStyle(Palette.danger)
                    .frame(width: Layout.setColCheck, height: Layout.tapTargetMin)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove set")
        }
        .frame(minHeight: Layout.setRowHeight)
    }

    // MARK: Helpers

    private func label(_ text: String) -> some View {
        Text(text).font(TypeScale.xs).foregroundStyle(Palette.textMuted).lineLimit(1)
    }

    private func title(_ field: SetField, _ e: RoutineDraft.Exercise) -> String {
        switch field {
        case .weight:
            let sign = e.template.weightInputMode == .bodyweightPlusAdded ? "+" : (e.template.type.isAssisted ? "−" : "")
            return sign + session.settings.weightUnit.label.uppercased()
        case .reps: return e.usesRepRange ? "REP RANGE" : "REPS"
        case .distance: return e.template.type.usesLongDistance ? session.settings.distanceUnit.label.uppercased() : "M"
        case .duration: return "TIME"
        }
    }

    private func width(_ field: SetField, _ e: RoutineDraft.Exercise) -> CGFloat {
        switch field {
        case .reps: return e.usesRepRange ? Layout.setColReps * 1.6 + Space.xs : Layout.setColReps
        default: return Layout.setColWeight
        }
    }

    private func distanceValue(_ metres: Double, _ type: ExerciseType) -> Double {
        type.usesLongDistance ? session.settings.distanceUnit.fromMetres(metres) : metres
    }

    private func metres(_ value: Double, _ type: ExerciseType) -> Double {
        type.usesLongDistance ? session.settings.distanceUnit.toMetres(value) : value
    }

    private func number(of j: Int, in exercise: RoutineDraft.Exercise) -> Int {
        max(1, exercise.sets.prefix(j + 1).filter { $0.type != .warmup }.count)
    }

    private func joinSuperset(_ id: String, with otherId: String) {
        guard let a = draft.exercises.firstIndex(where: { $0.id == id }),
              let b = draft.exercises.firstIndex(where: { $0.id == otherId }) else { return }
        let next = (draft.exercises.compactMap(\.supersetGroup).max() ?? 0) + 1
        let group = draft.exercises[b].supersetGroup ?? draft.exercises[a].supersetGroup ?? next
        if let old = draft.exercises[a].supersetGroup, old != group { dissolveIfAlone(old, leaving: id) }
        draft.exercises[a].supersetGroup = group
        draft.exercises[b].supersetGroup = group
        // Keep the superset together: move the exercise right after the group's last member.
        let moving = draft.exercises.remove(at: a)
        let last = draft.exercises.lastIndex { $0.supersetGroup == group } ?? (draft.exercises.count - 1)
        draft.exercises.insert(moving, at: last + 1)
    }

    private func leaveSuperset(_ id: String) {
        guard let i = draft.exercises.firstIndex(where: { $0.id == id }), let group = draft.exercises[i].supersetGroup else { return }
        draft.exercises[i].supersetGroup = nil
        dissolveIfAlone(group, leaving: id)
    }

    private func dissolveIfAlone(_ group: Int, leaving id: String) {
        let members = draft.exercises.indices.filter { draft.exercises[$0].supersetGroup == group && draft.exercises[$0].id != id }
        if members.count == 1 { draft.exercises[members[0]].supersetGroup = nil }
    }

    private func move(_ i: Int, by offset: Int) {
        let to = i + offset
        guard draft.exercises.indices.contains(to) else { return }
        draft.exercises.swapAt(i, to)
    }

    private func add(_ ids: [String]) {
        for id in ids {
            guard let t = try? session.db.exercise(id: id) else { continue }
            draft.exercises.append(RoutineDraft.Exercise(template: t, restSeconds: t.restSeconds,
                                                         sets: Array(repeating: RoutineDraft.Set(), count: 3).map { s in
                var copy = s
                copy.id = newID()
                return copy
            }))
        }
    }

    private func replace(_ exerciseId: String, with templateId: String?) {
        guard let templateId, let t = try? session.db.exercise(id: templateId),
              let i = draft.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        draft.exercises[i].template = t
        if !t.type.fields.contains(.reps) { draft.exercises[i].usesRepRange = false }
    }

    private func save() {
        do {
            try session.db.saveRoutine(draft)
            onSaved()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
