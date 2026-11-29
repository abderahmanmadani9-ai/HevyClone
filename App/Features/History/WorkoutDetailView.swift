import SwiftUI

/// S17: one finished workout, read-only. Editing comes with milestone 2.
struct WorkoutDetailView: View {
    let workoutId: String
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var bundle: WorkoutBundle?
    @State private var missing = false
    @State private var confirmDelete = false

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
            Text("This can't be undone.")
        }
        .onAppear(perform: load)
    }

    private func load() {
        bundle = try? session.db.workoutDetail(id: workoutId)
        missing = bundle == nil
    }

    private func delete() {
        try? session.db.deleteWorkout(id: workoutId)
        session.noteHistoryChanged()
        dismiss()
    }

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
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(exercise.template.title)
                .font(TypeScale.label)
                .foregroundStyle(Palette.accentText)
                .accessibilityAddTraits(.isHeader)
            if let notes = exercise.item.notes {
                Text(notes).font(TypeScale.sm).foregroundStyle(Palette.textMuted)
            }
            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { _, set in
                HStack(spacing: Space.sm) {
                    SetTypeChip(type: set.type, number: number(of: set, in: exercise))
                    Text(describe(set, type: exercise.template.type))
                        .font(TypeScale.numeric)
                        .foregroundStyle(Palette.text)
                    Spacer()
                    if let rpe = set.rpe {
                        Text("RPE \(Format.number(rpe, maxDecimals: 1))")
                            .font(TypeScale.xs)
                            .foregroundStyle(Palette.textMuted)
                    }
                }
                .accessibilityElement(children: .combine)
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

    private func describe(_ s: WorkoutSet, type: ExerciseType) -> String {
        let unit = session.settings.weightUnit
        let dUnit = session.settings.distanceUnit
        var parts: [String] = []
        for field in type.fields {
            switch field {
            case .weight:
                if let kg = s.weightKg {
                    parts.append((type.isAssisted ? "−" : "") + Format.weight(abs(kg), unit: unit))
                }
            case .reps:
                if let r = s.reps { parts.append("\(r) reps") }
            case .distance:
                if let m = s.distanceM {
                    parts.append(type.usesLongDistance
                                 ? "\(Format.number(dUnit.fromMetres(m))) \(dUnit.label)"
                                 : "\(Format.number(m, maxDecimals: 0)) m")
                }
            case .duration:
                if let d = s.durationS { parts.append(Format.duration(d)) }
            }
        }
        return parts.joined(separator: " × ")
    }
}
