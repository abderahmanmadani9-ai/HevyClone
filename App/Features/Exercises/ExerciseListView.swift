import SwiftUI

/// Profile › Exercises and records: browse the library, open an exercise's progress (S19),
/// create custom exercises (S05).
struct ExerciseListView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var query = ""
    @State private var exercises: [ExerciseTemplate] = []
    @State private var creating: CustomRoute?
    @State private var onlyMine = false

    struct CustomRoute: Identifiable { let id = UUID(); let draft: CustomExerciseDraft }

    var body: some View {
        List {
            Section {
                Toggle("Only my custom exercises", isOn: $onlyMine).tint(Palette.accent)
            }
            .listRowBackground(Palette.surface)
            Section {
                if exercises.isEmpty {
                    EmptyState(symbol: "magnifyingglass", title: "Nothing found",
                               message: onlyMine ? "You haven't created an exercise yet." : "Try another word.")
                        .listRowBackground(Color.clear)
                }
                ForEach(exercises) { e in
                    NavigationLink {
                        ExerciseDetailView(templateId: e.id)
                    } label: {
                        HStack(spacing: Space.sm) {
                        ExerciseMediaFrame(template: e, size: 48, cornerRadius: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(TypeScale.base).foregroundStyle(Palette.text)
                            Text(e.isCustom ? String(localized: "\(e.primaryMuscle.displayName) · custom") : e.primaryMuscle.displayName)
                                .font(TypeScale.sm)
                                .foregroundStyle(Palette.textMuted)
                        }
                        }
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $query, prompt: "Search exercises")
        .autocorrectionDisabled()
        .navigationTitle("Exercises")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = CustomRoute(draft: CustomExerciseDraft()) } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Create exercise")
            }
        }
        .sheet(item: $creating, onDismiss: load) { route in
            CustomExerciseEditorView(original: route.draft).environment(session)
        }
        .onAppear(perform: load)
        .onChange(of: query) { _, _ in load() }
        .onChange(of: onlyMine) { _, _ in load() }
    }

    private func load() {
        let all = (try? session.db.exercises(matching: query)) ?? []
        exercises = onlyMine ? all.filter(\.isCustom) : all
    }
}
