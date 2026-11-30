import SwiftUI
import UIKit

/// Identifies an exercise to open in a sheet.
struct TemplateRoute: Identifiable, Hashable { let id: String }

/// S06: the workout in progress. With an editing session it is also the editor of a
/// finished workout (F09): Cancel restores it, Save keeps the changes.
struct LiveWorkoutView: View {
    @Environment(WorkoutSession.self) private var session
    var onFinished: () -> Void

    @State private var showPicker = false
    @State private var replacing: ReplaceTarget?
    @State private var showFinish = false
    @State private var confirmDiscard = false
    @State private var confirmCancel = false
    @State private var detail: TemplateRoute?
    @State private var editingStart = false
    @State private var reordering = false
    @State private var startDraft = Date()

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
                    if session.isEditing {
                        Button("Cancel") { confirmCancel = true }
                    } else {
                        Button { session.isPresented = false } label: {
                            Image(systemName: "chevron.down")
                        }
                        .accessibilityLabel("Minimise workout")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(session.isEditing ? "Save" : "Finish") { showFinish = true }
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
            .overlay(alignment: .top) {
                if let banner = session.banner {
                    Toast(text: banner, symbol: "trophy.fill", tint: Palette.record)
                        .padding(.top, Space.xs)
                        .padding(.horizontal, Layout.screenMargin)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .onTapGesture { session.banner = nil }
                }
            }
            .animation(.snappy, value: session.banner)
            .task(id: session.banner) {
                guard session.banner != nil else { return }
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                session.banner = nil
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
        .sheet(item: $detail) { route in
            NavigationStack {
                ExerciseDetailView(templateId: route.id)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { detail = nil }
                        }
                    }
            }
            .environment(session)
        }
        .sheet(isPresented: $reordering) {
            ReorderExercisesView().environment(session)
        }
        .sheet(isPresented: $editingStart) {
            NavigationStack {
                Form {
                    DatePicker("Started at", selection: $startDraft, in: ...Date())
                    Text("Forgot to start on time? Move the start back and the duration follows.")
                        .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                }
                .navigationTitle("Start time")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editingStart = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            session.setStartTime(startDraft)
                            editingStart = false
                        }.bold()
                    }
                }
            }
            .presentationDetents([.medium])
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
        .confirmationDialog("Throw away your changes?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Throw away changes", role: .destructive) {
                session.cancelEdits()
                onFinished()
            }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("The workout goes back to how it was.")
        }
        .alert("Something went wrong", isPresented: errorShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.errorMessage ?? "")
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = !session.isEditing && session.settings.keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var navigationTitle: String {
        let title = session.bundle?.workout.title ?? ""
        if session.isEditing { return title.isEmpty ? "Edit workout" : title }
        return title.isEmpty ? "Workout" : title
    }

    private var errorShown: Binding<Bool> {
        Binding(get: { session.errorMessage != nil && !showFinish },
                set: { if !$0 { session.errorMessage = nil } })
    }

    private func content(_ bundle: WorkoutBundle) -> some View {
        ScrollViewReader { proxy in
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
                        ExerciseCardView(exercise: exercise, index: index, count: bundle.exercises.count,
                                         onReplace: { replacing = ReplaceTarget(id: exercise.id) },
                                         onShowDetail: { detail = TemplateRoute(id: exercise.template.id) },
                                         onReorder: { reordering = true })
                            .id(exercise.id)
                    }
                    Button {
                        showPicker = true
                    } label: {
                        Label("Add exercise", systemImage: "plus")
                    }
                    .buttonStyle(.app(.tinted, size: .lg, fullWidth: true))
                }
                if !session.isEditing {
                    Button("Discard workout", role: .destructive) { confirmDiscard = true }
                        .buttonStyle(.app(.destructiveGhost))
                        .padding(.top, Space.xs)
                } else {
                    Text("Ticked sets are kept when you save. Unticked ones are dropped.")
                        .font(TypeScale.xs)
                        .foregroundStyle(Palette.textMuted)
                        .padding(.top, Space.xs)
                }
            }
            .padding(.horizontal, Layout.screenMargin)
            .padding(.bottom, Space.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: session.scrollTarget) { _, target in
            guard let target else { return }
            withAnimation(.snappy) { proxy.scrollTo(target, anchor: .top) }
            session.scrollTarget = nil
        }
        }
    }

    private func header(_ bundle: WorkoutBundle) -> some View {
        HStack(alignment: .top, spacing: Space.xl) {
            Button {
                startDraft = bundle.workout.startTime
                editingStart = true
            } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    StatTile(value: Format.duration(bundle.workout.elapsedSeconds(now: context.date)), label: "Duration")
                }
            }
            .buttonStyle(.plain)
            .disabled(session.isEditing)
            .accessibilityHint("Change when the workout started")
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
