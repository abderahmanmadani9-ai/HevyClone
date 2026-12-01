import SwiftUI

/// S16: finished workouts, newest first, with the calendar and every personal record.
struct HistoryListView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var cards: [WorkoutCard] = []
    @State private var pendingDelete: WorkoutCard?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let loadError {
                EmptyState(symbol: "exclamationmark.triangle", title: "History couldn't load", message: loadError)
            } else if cards.isEmpty {
                EmptyState(symbol: "clock.arrow.circlepath",
                           title: "Nothing logged yet",
                           message: "Finished workouts show up here, newest first.",
                           actionTitle: session.bundle == nil ? "Start a workout" : nil) {
                    session.startEmptyWorkout()
                }
            } else {
                List {
                    Section {
                        NavigationLink { CalendarView() } label: {
                            Label("Calendar", systemImage: "calendar")
                        }
                        NavigationLink { RecordsHistoryView() } label: {
                            Label("Personal records", systemImage: "trophy")
                        }
                    }
                    .listRowBackground(Palette.surface)
                    ForEach(cards) { card in
                        NavigationLink(value: card.id) { HistoryRow(card: card, unit: session.settings.weightUnit) }
                            .listRowBackground(Palette.surface)
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = card }
                            }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .screenBackground()
        .navigationTitle("History")
        .navigationDestination(for: String.self) { id in WorkoutDetailView(workoutId: id) }
        .activeWorkoutBar()
        .onAppear(perform: load)
        .onChange(of: session.historyVersion) { _, _ in load() }
        .confirmationDialog("Delete this workout?", isPresented: deleteShown, titleVisibility: .visible,
                            presenting: pendingDelete) { card in
            Button("Delete \(card.title)", role: .destructive) { delete(card) }
        } message: { _ in
            Text("This can't be undone.")
        }
    }

    private var deleteShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func load() {
        do {
            cards = try session.db.finishedWorkouts()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func delete(_ card: WorkoutCard) {
        do {
            try session.db.deleteWorkout(id: card.id)
            session.noteHistoryChanged()
        } catch {
            loadError = error.localizedDescription
        }
    }
}

struct HistoryRow: View {
    let card: WorkoutCard
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title)
                    .font(TypeScale.label)
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
                Text(card.startTime.formatted(date: .complete, time: .shortened))
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.textMuted)
            }
            HStack(spacing: Space.xl) {
                StatTile(value: Format.workoutLength(card.durationSeconds), label: "Duration")
                StatTile(value: Format.volume(card.volumeKg, unit: unit), label: "Volume")
                StatTile(value: "\(card.setCount)", label: "Sets")
                if card.recordCount > 0 {
                    StatTile(value: "\(card.recordCount)", label: "Records")
                }
            }
            if !card.exerciseNames.isEmpty {
                Text(card.exerciseNames.joined(separator: ", "))
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.textMuted)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, Space.xs)
        .accessibilityElement(children: .combine)
    }
}
