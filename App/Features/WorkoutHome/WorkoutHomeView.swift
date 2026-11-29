import SwiftUI

/// S02: start a workout. Routines (S03, S24) arrive in milestone 2; their place is stubbed here.
struct WorkoutHomeView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var askAboutRunning = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                SectionHeader(title: "Quick start")
                Button {
                    if session.bundle != nil {
                        askAboutRunning = true
                    } else {
                        session.startEmptyWorkout()
                    }
                } label: {
                    Label("Start an empty workout", systemImage: "plus")
                }
                .buttonStyle(.app(.primary, size: .lg, fullWidth: true))

                if let bundle = session.bundle {
                    runningCard(bundle)
                }

                SectionHeader(title: "Routines")
                    .padding(.top, Space.md)
                EmptyState(symbol: "list.bullet.rectangle",
                           title: "Routines are on the way",
                           message: "Saving workouts you repeat comes in the next build. Until then, start empty and add exercises.")
                    .card()
            }
            .padding(.horizontal, Layout.screenMargin)
            .padding(.bottom, Space.xxl)
        }
        .screenBackground()
        .navigationTitle("Workout")
        .activeWorkoutBar()
        .confirmationDialog("A workout is already running", isPresented: $askAboutRunning, titleVisibility: .visible) {
            Button("Resume it") { session.isPresented = true }
            Button("Discard it and start new", role: .destructive) { session.discardAndStartNew() }
        }
    }

    private func runningCard(_ bundle: WorkoutBundle) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("In progress")
                    .font(TypeScale.xs)
                    .foregroundStyle(Palette.accentText)
                Text("\(bundle.exercises.count) exercises · \(session.completedSetCount) sets done")
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.text)
            }
            Spacer()
            Button("Resume") { session.isPresented = true }
                .buttonStyle(.app(.tinted, size: .sm))
        }
        .card()
    }
}
