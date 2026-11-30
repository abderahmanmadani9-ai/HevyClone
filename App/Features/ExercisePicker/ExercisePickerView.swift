import SwiftUI

/// S04: search the library and pick one exercise (replace) or several (add).
struct ExercisePickerView: View {
    enum Mode { case add, replace }

    let mode: Mode
    let onDone: ([String]) -> Void

    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var muscle: Muscle?
    @State private var equipment: Equipment?
    @State private var selection: [String] = []
    @State private var results: [ExerciseTemplate] = []
    @State private var recent: [ExerciseTemplate] = []
    @State private var loadError: String?
    @State private var creating = false
    @State private var secondary: [String: [Muscle]] = [:]

    private var filterKey: String { "\(query)|\(muscle?.rawValue ?? "")|\(equipment?.rawValue ?? "")" }
    private var isFiltering: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty || muscle != nil || equipment != nil }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    filters
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: Layout.screenMargin, bottom: 0, trailing: Layout.screenMargin))

                if let loadError {
                    Section { Text(loadError).foregroundStyle(Palette.danger) }
                } else if results.isEmpty {
                    Section {
                        EmptyState(symbol: "magnifyingglass",
                                   title: "No exercise found",
                                   message: "Try another word, clear the filters, or create it.",
                                   actionTitle: query.isEmpty ? "Create an exercise" : "Create “\(query)”") { creating = true }
                    }
                    .listRowBackground(Color.clear)
                } else {
                    if !isFiltering && !recent.isEmpty {
                        Section("Recent") {
                            ForEach(recent) { row($0) }
                        }
                    }
                    Section(isFiltering ? "\(results.count) results" : "All exercises") {
                        ForEach(results) { row($0) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .screenBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .autocorrectionDisabled()
            .navigationTitle(mode == .add ? "Add exercises" : "Replace exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create") { creating = true }
                        .accessibilityHint("Create a custom exercise")
                }
            }
            .sheet(isPresented: $creating) {
                CustomExerciseEditorView(original: CustomExerciseDraft(title: query)) { created in
                    query = ""
                    muscle = nil
                    equipment = nil
                    select(created)
                    load()
                }
                .environment(session)
            }
            .safeAreaInset(edge: .bottom) {
                if mode == .add {
                    Button(addTitle) {
                        onDone(selection)
                        dismiss()
                    }
                    .buttonStyle(.app(.primary, size: .lg, fullWidth: true))
                    .disabled(selection.isEmpty)
                    .padding(.horizontal, Layout.screenMargin)
                    .padding(.vertical, Space.xs)
                    .background(Palette.bg)
                }
            }
            .task(id: filterKey) { load() }
        }
    }

    private var addTitle: String {
        switch selection.count {
        case 0: return "Pick exercises"
        case 1: return "Add 1 exercise"
        default: return "Add \(selection.count) exercises"
        }
    }

    private var filters: some View {
        HStack(spacing: Space.xs) {
            Menu {
                Button("Any equipment") { equipment = nil }
                ForEach(Equipment.allCases.sorted { $0.displayName < $1.displayName }, id: \.self) { e in
                    Button(e.displayName) { equipment = e }
                }
            } label: {
                FilterChip(title: equipment?.displayName ?? "Any equipment", isSelected: equipment != nil)
            }
            Menu {
                Button("Any muscle") { muscle = nil }
                ForEach(Muscle.allCases.sorted { $0.displayName < $1.displayName }, id: \.self) { m in
                    Button(m.displayName) { muscle = m }
                }
            } label: {
                FilterChip(title: muscle?.displayName ?? "Any muscle", isSelected: muscle != nil)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Space.xxs)
    }

    private func row(_ exercise: ExerciseTemplate) -> some View {
        let isSelected = selection.contains(exercise.id)
        return Button {
            select(exercise)
        } label: {
            HStack(spacing: Space.sm) {
                Image(systemName: exercise.equipment.symbol)
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.textMuted)
                    .frame(width: Layout.thumbSize, height: Layout.thumbSize)
                    .background(Palette.surface2, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.title)
                        .font(TypeScale.base)
                        .foregroundStyle(Palette.text)
                    Text(([exercise.primaryMuscle] + (secondary[exercise.id] ?? [])).map(\.displayName).joined(separator: " · "))
                        .font(TypeScale.sm)
                        .foregroundStyle(Palette.textMuted)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(TypeScale.lg)
                        .foregroundStyle(Palette.accentText)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? Palette.accentSubtle : Palette.surface)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func select(_ exercise: ExerciseTemplate) {
        switch mode {
        case .replace:
            onDone([exercise.id])
            dismiss()
        case .add:
            if let i = selection.firstIndex(of: exercise.id) {
                selection.remove(at: i)
            } else {
                selection.append(exercise.id)
            }
        }
    }

    private func load() {
        do {
            results = try session.db.exercises(matching: query, muscle: muscle, equipment: equipment)
            if secondary.isEmpty { secondary = try session.db.writer.read { try AppDatabase.secondaryMuscles($0) } }
            if recent.isEmpty {
                let ids = try session.db.recentExerciseIds()
                recent = try ids.compactMap { try session.db.exercise(id: $0) }
            }
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}
