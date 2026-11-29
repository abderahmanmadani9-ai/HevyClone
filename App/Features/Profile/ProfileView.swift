import SwiftUI

/// Profile tab: entry points to progress screens (stubs until milestone 2-3) and settings (S22).
struct ProfileView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var workoutCount = 0

    var body: some View {
        List {
            Section {
                HStack(spacing: Space.xl) {
                    StatTile(value: "\(workoutCount)", label: "Workouts")
                    StatTile(value: session.settings.weightUnit.label, label: "Weight unit")
                }
                .padding(.vertical, Space.xs)
            }
            .listRowBackground(Palette.surface)

            Section("Progress") {
                NavigationLink { StatisticsView() } label: { Label("Statistics", systemImage: "chart.bar.xaxis") }
                NavigationLink {
                    ExerciseListView()
                } label: {
                    Label("Exercises and records", systemImage: "trophy")
                }
                NavigationLink { CalendarView() } label: { Label("Calendar", systemImage: "calendar") }
                stub("Body measurements", symbol: "ruler", id: "S21")
            }
            .listRowBackground(Palette.surface)

            Section {
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                NavigationLink {
                    DesignGalleryView()
                } label: {
                    Label("Design gallery", systemImage: "paintpalette")
                }
            } footer: {
                Text("Forge \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
            }
            .listRowBackground(Palette.surface)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Profile")
        .activeWorkoutBar()
        .onAppear { workoutCount = (try? session.db.finishedWorkoutCount()) ?? 0 }
        .onChange(of: session.historyVersion) { _, _ in
            workoutCount = (try? session.db.finishedWorkoutCount()) ?? 0
        }
    }

    private func stub(_ title: String, symbol: String, id: String) -> some View {
        NavigationLink {
            ComingSoonView(title: title, screenId: id)
        } label: {
            Label(title, systemImage: symbol)
        }
    }
}

/// Placeholder for screens of later milestones, so every route exists from day one.
struct ComingSoonView: View {
    let title: String
    let screenId: String

    var body: some View {
        EmptyState(symbol: "hammer",
                   title: "Not built yet",
                   message: "\(title) (\(screenId)) is planned in a later milestone. Your workouts are already being recorded for it.")
            .frame(maxHeight: .infinity)
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}
