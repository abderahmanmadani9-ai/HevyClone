import SwiftUI

/// S05: create or edit a custom exercise.
struct CustomExerciseEditorView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let original: CustomExerciseDraft
    var onSaved: (ExerciseTemplate) -> Void = { _ in }

    @State private var draft = CustomExerciseDraft()
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Exercise name", text: $draft.title)
                        .font(TypeScale.label)
                        .autocorrectionDisabled()
                }
                Section {
                    Picker("Tracked as", selection: $draft.type) {
                        ForEach(ExerciseType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    Picker("Equipment", selection: $draft.equipment) {
                        ForEach(Equipment.allCases.sorted { $0.displayName < $1.displayName }, id: \.self) {
                            Text($0.displayName).tag($0)
                        }
                    }
                } footer: {
                    Text(typeHelp)
                }
                Section {
                    Picker("Main muscle", selection: $draft.primaryMuscle) {
                        ForEach(sortedMuscles, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    NavigationLink {
                        SecondaryMusclePicker(selection: $draft.secondary, primary: draft.primaryMuscle)
                    } label: {
                        LabeledContent("Other muscles", value: secondarySummary)
                    }
                } footer: {
                    Text("Muscles decide where this exercise counts in your statistics.")
                }
            }
            .tint(Palette.accent)
            .navigationTitle(original.id == nil ? "New exercise" : "Edit exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).bold().disabled(!draft.isValid)
                }
            }
            .alert("Can't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                draft = original
            }
        }
    }

    private var sortedMuscles: [Muscle] { Muscle.allCases.sorted { $0.displayName < $1.displayName } }

    private var secondarySummary: String {
        let names = draft.secondary.filter { $0 != draft.primaryMuscle }.map(\.displayName).sorted()
        return names.isEmpty ? "None" : names.joined(separator: ", ")
    }

    private var typeHelp: String {
        switch draft.type {
        case .weightReps: return "Weight and reps for each set, e.g. 80 kg × 8."
        case .repsOnly: return "Reps only, e.g. band exercises."
        case .bodyweightReps: return "Reps with your body weight, e.g. pull-ups."
        case .bodyweightAssistedReps: return "Reps with assistance; the weight is the help you get."
        case .duration: return "Time only, e.g. a plank."
        case .weightDuration: return "Weight held for a time."
        case .distanceDuration: return "Distance and time, e.g. a run."
        case .shortDistanceWeight: return "Weight carried or pushed over metres, e.g. a sled."
        }
    }

    private func save() {
        do {
            let saved = try session.db.saveCustomExercise(draft)
            onSaved(saved)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct SecondaryMusclePicker: View {
    @Binding var selection: Set<Muscle>
    let primary: Muscle

    var body: some View {
        List {
            ForEach(Muscle.allCases.filter { $0 != primary }.sorted { $0.displayName < $1.displayName }, id: \.self) { m in
                Button {
                    if selection.contains(m) { selection.remove(m) } else { selection.insert(m) }
                } label: {
                    HStack {
                        Text(m.displayName).foregroundStyle(Palette.text)
                        Spacer()
                        if selection.contains(m) {
                            Image(systemName: "checkmark").foregroundStyle(Palette.accentText)
                        }
                    }
                }
                .accessibilityAddTraits(selection.contains(m) ? .isSelected : [])
            }
        }
        .navigationTitle("Other muscles")
        .navigationBarTitleDisplayMode(.inline)
    }
}
