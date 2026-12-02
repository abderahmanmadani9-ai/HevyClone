import SwiftUI

/// S14: name, time, body weight and notes before the workout goes into history.
struct FinishWorkoutView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void

    @State private var title = ""
    @State private var notes = ""
    @State private var start = Date()
    @State private var minutes = 1
    @State private var error: String?
    @State private var loaded = false
    @State private var routineChanged = false
    @State private var updateRoutine = false
    /// Body weight in kg for this workout's ranked scores.
    @State private var bodyweightKg: Double?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(AppDatabase.defaultTitle(for: start), text: $title)
                        .font(TypeScale.label)
                } header: {
                    Text("Name")
                }

                Section("Summary") {
                    LabeledContent("Volume", value: Format.volume(session.volumeKg, unit: session.settings.weightUnit))
                    LabeledContent("Sets done", value: "\(session.completedSetCount)")
                    LabeledContent("Exercises", value: "\(session.bundle?.exercises.count ?? 0)")
                }

                if session.hasRankedExercise || bodyweightKg != nil {
                    Section {
                        HStack {
                            Text("Body weight (\(unit.rawValue))")
                            Spacer()
                            ValueField(value: bodyweightKg.map { unit.fromKg($0) }, hint: unit == .kg ? "80" : "175",
                                       label: String(localized: "Body weight"),
                                       format: { Format.number($0, maxDecimals: 1) }, parse: Format.parseNumber) { v in
                                bodyweightKg = v.flatMap { $0 > 0 ? unit.toKg($0) : nil }
                            }
                        }
                    } header: {
                        Text("Body weight")
                    } footer: {
                        Text("Ranks compare your lifts with your body weight. It is saved with this workout and as today's weigh-in.")
                    }
                }

                Section("When") {
                    DatePicker("Started", selection: $start, in: ...Date())
                    Stepper(value: $minutes, in: 1...600) {
                        LabeledContent("Duration", value: Format.workoutLength(minutes * 60))
                    }
                }

                if routineChanged {
                    Section {
                        Toggle("Update the routine with today's exercises and sets", isOn: $updateRoutine)
                            .tint(Palette.accent)
                    } footer: {
                        Text("Today's workout differs from the routine it started from.")
                    }
                }

                Section("Notes") {
                    TextField("How did it go?", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                }

                Section {
                    Text("Sets you didn't tick are left out.")
                        .font(TypeScale.xs)
                        .foregroundStyle(Palette.textMuted)
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle(session.isEditing ? "Save changes" : "Save workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.bold()
                }
            }
            .alert("Can't save yet", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded, let w = session.bundle?.workout else { return }
        loaded = true
        title = w.title
        start = w.startTime
        minutes = max(1, Int((Double(w.elapsedSeconds()) / 60).rounded()))
        // Forgot to press Finish? Propose ending at the last ticked set.
        if let b = session.bundle, !session.isEditing, Date().timeIntervalSince(b.lastActivity) > 30 * 60,
           b.lastActivity > w.startTime {
            minutes = max(1, Int((b.lastActivity.timeIntervalSince(w.startTime) / 60).rounded()))
        }
        routineChanged = session.routineDiffers()
        bodyweightKg = session.bodyweightKg
    }

    private var unit: WeightUnit { session.settings.weightUnit }

    private func save() {
        // Required when saving a live workout; editing an old one (imported, or before weigh-ins) can go without.
        if session.hasRankedExercise && bodyweightKg == nil && !session.isEditing {
            error = String(localized: "Enter your body weight: ranked exercises are scored against it.")
            return
        }
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        if session.finish(title: title, notes: notes, start: start, end: end, updateRoutine: updateRoutine,
                          bodyweightKg: bodyweightKg) {
            dismiss()
            onSaved()
        } else {
            error = session.errorMessage
            session.errorMessage = nil
        }
    }
}
