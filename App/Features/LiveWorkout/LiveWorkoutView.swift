import SwiftUI
import UIKit

/// S06: the workout in progress.
struct LiveWorkoutView: View {
    @Environment(WorkoutSession.self) private var session
    var onFinished: () -> Void

    @State private var showPicker = false
    @State private var replacing: ReplaceTarget?
    @State private var showFinish = false
    @State private var confirmDiscard = false

    struct ReplaceTarget: Identifiable { let id: String }

    var body: some View {
        NavigationStack {
            Group {
                if let bundle = session.bundle {
                    content(bundle)
                } else {
                    EmptyState(symbol: "figure.strengthtraining.traditional",
                               title: "No workout running",
                               message: "Start one from the Workout tab.")
                }
            }
            .screenBackground()
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { session.isPresented = false } label: {
                        Image(systemName: "chevron.down")
                    }
                    .accessibilityLabel("Minimise workout")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Finish") { showFinish = true }
                        .buttonStyle(.app(.primary, size: .sm))
                        .disabled(session.bundle == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { dismissKeyboard() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if session.restEndsAt != nil {
                    RestTimerOverlay()
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(mode: .add) { ids in session.addExercises(ids) }
                .environment(session)
        }
        .sheet(item: $replacing) { target in
            ExercisePickerView(mode: .replace) { ids in
                if let id = ids.first { session.replaceExercise(target.id, with: id) }
            }
            .environment(session)
        }
        .sheet(isPresented: $showFinish) {
            FinishWorkoutView(onSaved: onFinished)
                .environment(session)
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) { session.discard() }
        } message: {
            Text("Every set you logged in it will be deleted.")
        }
        .alert("Something went wrong", isPresented: errorShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.errorMessage ?? "")
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = session.settings.keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var navigationTitle: String {
        let title = session.bundle?.workout.title ?? ""
        return title.isEmpty ? "Workout" : title
    }

    private var errorShown: Binding<Bool> {
        Binding(get: { session.errorMessage != nil && !showFinish },
                set: { if !$0 { session.errorMessage = nil } })
    }

    private func content(_ bundle: WorkoutBundle) -> some View {
        ScrollView {
            VStack(spacing: Layout.cardGap) {
                header(bundle)
                if bundle.exercises.isEmpty {
                    EmptyState(symbol: "dumbbell",
                               title: "No exercises yet",
                               message: "Add your first exercise, then tick each set as you finish it.",
                               actionTitle: "Add exercise") { showPicker = true }
                } else {
                    ForEach(Array(bundle.exercises.enumerated()), id: \.element.id) { index, exercise in
                        ExerciseCardView(exercise: exercise, index: index, count: bundle.exercises.count) {
                            replacing = ReplaceTarget(id: exercise.id)
                        }
                    }
                    Button {
                        showPicker = true
                    } label: {
                        Label("Add exercise", systemImage: "plus")
                    }
                    .buttonStyle(.app(.tinted, size: .lg, fullWidth: true))
                }
                Button("Discard workout", role: .destructive) { confirmDiscard = true }
                    .buttonStyle(.app(.destructiveGhost))
                    .padding(.top, Space.xs)
            }
            .padding(.horizontal, Layout.screenMargin)
            .padding(.bottom, Space.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func header(_ bundle: WorkoutBundle) -> some View {
        HStack(alignment: .top, spacing: Space.xl) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                StatTile(value: Format.duration(bundle.workout.elapsedSeconds(now: context.date)), label: "Duration")
            }
            StatTile(value: Format.volume(session.volumeKg, unit: session.settings.weightUnit), label: "Volume")
            StatTile(value: "\(session.completedSetCount)", label: "Sets")
            Spacer(minLength: 0)
        }
        .padding(.vertical, Space.xs)
    }
}

/// S11: the countdown shown after a set is ticked.
struct RestTimerOverlay: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        if let end = session.restEndsAt {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                let remaining = max(0, end.timeIntervalSince(context.date))
                let total = max(1, Double(session.restTotalSeconds))
                VStack(spacing: Space.sm) {
                    HStack(spacing: Space.xs) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Rest")
                                .font(TypeScale.xs)
                                .foregroundStyle(Palette.textMuted)
                            Text(Format.duration(Int(remaining.rounded(.up))))
                                .font(TypeScale.lg.monospacedDigit())
                                .foregroundStyle(Palette.text)
                        }
                        .accessibilityElement(children: .combine)
                        Spacer()
                        Button("−15") { session.adjustRest(by: -15) }
                            .buttonStyle(.app(.secondary, size: .sm))
                            .accessibilityLabel("Subtract 15 seconds")
                        Button("+15") { session.adjustRest(by: 15) }
                            .buttonStyle(.app(.secondary, size: .sm))
                            .accessibilityLabel("Add 15 seconds")
                        Button("Skip") { session.skipRest() }
                            .buttonStyle(.app(.ghost, size: .sm))
                            .accessibilityLabel("Skip rest")
                    }
                    ProgressView(value: min(remaining, total), total: total)
                        .tint(remaining <= 5 ? Palette.warning : Palette.accent)
                        .accessibilityHidden(true)
                }
                .padding(Space.md)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
                .padding(.horizontal, Space.sm)
                .padding(.bottom, Space.xs)
            }
        }
    }
}
