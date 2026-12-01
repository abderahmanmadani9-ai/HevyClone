import SwiftUI

/// S17: one finished workout, with its records. Its menu edits it (F09), repeats it,
/// turns it into a routine (F10) or deletes it.
struct WorkoutDetailView: View {
    let workoutId: String
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var bundle: WorkoutBundle?
    @State private var records: [PersonalRecord] = []
    @State private var missing = false
    @State private var confirmDelete = false
    @State private var editSession: WorkoutSession?
    @State private var routineDraft: DraftRoute?
    @State private var info: String?

    var body: some View {
        ScrollView {
            if let bundle {
                VStack(alignment: .leading, spacing: Layout.cardGap) {
                    summary(bundle)
                    ForEach(bundle.exercises) { exercise in
                        exerciseCard(exercise)
                    }
                }
                .padding(.horizontal, Layout.screenMargin)
                .padding(.bottom, Space.xxl)
            } else if missing {
                EmptyState(symbol: "questionmark.folder", title: "Workout not found",
                           message: "It may have been deleted.")
            }
        }
        .screenBackground()
        .navigationTitle(bundle?.workout.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit workout", systemImage: "pencil") {
                        editSession = WorkoutSession(db: session.db, editing: workoutId)
                    }
                    Button("Repeat this workout", systemImage: "arrow.clockwise") { repeatWorkout() }
                    Button("Save as routine", systemImage: "list.bullet.rectangle") {
                        if let draft = try? session.db.routineDraft(fromWorkout: workoutId) {
                            routineDraft = DraftRoute(draft: draft)
                        }
                    }
                    Divider()
                    Button("Delete workout", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Workout options")
                .disabled(bundle == nil)
            }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive, action: delete)
        } message: {
            Text("This can't be undone. Records are recalculated without it.")
        }
        .fullScreenCover(item: $editSession, onDismiss: load) { edit in
            LiveWorkoutView(onFinished: {
                editSession = nil
                session.noteHistoryChanged()
            })
            .environment(edit)
        }
        .sheet(item: $routineDraft) { route in
            RoutineEditorView(original: route.draft, onSaved: { info = "Routine saved in the Workout tab" })
                .environment(session)
        }
        .alert(info ?? "", isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .onAppear(perform: load)
    }

    private func load() {
        bundle = try? session.db.workoutDetail(id: workoutId)
        records = (try? session.db.records(forWorkout: workoutId)) ?? []
        missing = bundle == nil
    }

    private func delete() {
        try? session.db.deleteWorkout(id: workoutId)
        session.noteHistoryChanged()
        dismiss()
    }

    private func repeatWorkout() {
        if session.bundle != nil {
            info = "Finish or discard the workout in progress first."
        } else {
            session.copyWorkout(workoutId)
        }
    }

    // MARK: Parts

    private func summary(_ bundle: WorkoutBundle) -> some View {
        let w = bundle.workout
        let sets = bundle.allSets
        let include = session.settings.includeWarmupsInStats
        return VStack(alignment: .leading, spacing: Space.sm) {
            Text(w.startTime.formatted(date: .complete, time: .shortened))
                .font(TypeScale.sm)
                .foregroundStyle(Palette.textMuted)
            HStack(spacing: Space.xl) {
                StatTile(value: Format.workoutLength(w.elapsedSeconds()), label: "Duration")
                StatTile(value: Format.volume(Metrics.volume(of: sets, includeWarmups: include),
                                              unit: session.settings.weightUnit), label: "Volume")
                StatTile(value: "\(Metrics.countedSets(sets, includeWarmups: include))", label: "Sets")
                if !records.isEmpty {
                    StatTile(value: "\(records.count)", label: "Records")
                }
            }
            if let notes = w.notes {
                Text(notes)
                    .font(TypeScale.base)
                    .foregroundStyle(Palette.text)
            }
        }
        .card()
    }

    private func exerciseCard(_ exercise: WorkoutExerciseBundle) -> some View {
        let sessionRecords = records.filter { $0.exerciseTemplateId == exercise.template.id && $0.workoutSetId == nil }
        return VStack(alignment: .leading, spacing: Space.xs) {
            NavigationLink {
                ExerciseDetailView(templateId: exercise.template.id)
            } label: {
                HStack {
                    Text(exercise.template.title)
                        .font(TypeScale.label)
                        .foregroundStyle(Palette.accentText)
                    Image(systemName: "chevron.right")
                        .font(TypeScale.xs)
                        .foregroundStyle(Palette.textMuted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            if let notes = exercise.item.notes {
                Text(notes).font(TypeScale.sm).foregroundStyle(Palette.textMuted)
            }
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { _, set in
                HStack(spacing: Space.sm) {
                    SetTypeChip(type: set.type, number: number(of: set, in: exercise))
                    Text(SetDescription.text(set, type: exercise.template.type, settings: session.settings, mode: exercise.template.weightInputMode)
                            .replacingOccurrences(of: "^[WFD]  ", with: "", options: .regularExpression))
                        .font(TypeScale.numeric)
                        .foregroundStyle(Palette.text)
                    Spacer()
                    let setRecords = records.filter { $0.workoutSetId == set.id }
                    if let first = setRecords.first {
                        RecordBadge(label: setRecords.count > 1 ? "\(first.kind.badge) +\(setRecords.count - 1)" : first.kind.badge)
                    }
                    if let rpe = set.rpe {
                        Text("RPE \(Format.number(rpe, maxDecimals: 1))")
                            .font(TypeScale.xs)
                            .foregroundStyle(Palette.textMuted)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if !sessionRecords.isEmpty {
                HStack {
                    ForEach(sessionRecords) { r in RecordBadge(label: r.kind.badge) }
                }
            }
        }
        .card()
    }

    private func number(of set: WorkoutSet, in exercise: WorkoutExerciseBundle) -> Int {
        var n = 0
        for s in exercise.sets {
            if s.type != .warmup { n += 1 }
            if s.id == set.id { break }
        }
        return max(n, 1)
    }
}
