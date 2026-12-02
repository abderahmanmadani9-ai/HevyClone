import SwiftUI

enum AppTab: Hashable { case home, ranks, history, profile }

/// The app shell: status header, four tabs with the + button in the middle of the bar,
/// the live workout as a full-screen cover, toasts on top.
struct RootView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var tab: AppTab = .home
    /// Bumped to send a tab back to its first screen (tap on the tab you are already on).
    @State private var stackIDs: [AppTab: Int] = [:]
    @State private var toast: String?
    @State private var showCalculator = false
    @State private var showStartMenu = false
    @State private var startRoutines: [RoutineCard] = []
    @State private var summary: TemplateRoute?
    @State private var onboarding = false
    @State private var askIdle = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var session = session
        // Four navigation stacks kept alive side by side; only the selected one is shown and touchable.
        // (No system TabView: its hidden bar came back, empty, on pushed screens and swallowed taps
        // on the custom tab bar.)
        ZStack {
            tabRoot(.home) { WorkoutHomeView() }
            tabRoot(.ranks) { RanksView() }
            tabRoot(.history) { HistoryListView() }
            tabRoot(.profile) { ProfileView() }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            StatusHeader(onAvatar: { showRoot(.profile) }, onCalculator: { showCalculator = true })
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MainTabBar(tab: $tab, workoutRunning: session.bundle != nil, onSelect: select, onPlus: plusTapped)
        }
        .tint(Palette.accent)
        .sheet(isPresented: $showCalculator) {
            NavigationStack {
                RankCalculatorView()
                    .navigationTitle("Rank calculator")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showCalculator = false } }
                    }
            }
            .environment(session)
        }
        .confirmationDialog("Start a workout", isPresented: $showStartMenu, titleVisibility: .visible) {
            Button("Empty workout") { session.startEmptyWorkout() }
            ForEach(startRoutines.prefix(6)) { card in
                Button(card.routine.title) { session.startRoutine(card.routine.id) }
            }
            if !startRoutines.isEmpty {
                Button("All routines…") { showRoot(.home) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $session.isPresented, onDismiss: {
            // Just saved: show the summary (S15) once the workout screen is gone.
            if let id = session.lastSavedWorkoutId {
                session.lastSavedWorkoutId = nil
                summary = TemplateRoute(id: id)
            }
        }) {
            LiveWorkoutView(onFinished: { showRoot(.history) })
                .environment(session)
        }
        .sheet(item: $summary) { route in
            WorkoutSummaryView(workoutId: route.id).environment(session)
        }
        .sheet(isPresented: $onboarding) {
            OnboardingView().environment(session)
        }
        .alert("Still training?", isPresented: $askIdle) {
            Button("Save it, ending at my last set") { session.finishAtLastActivity() }
            Button("Keep going") { session.isPresented = true }
            Button("Discard it", role: .destructive) { session.discard() }
        } message: {
            Text("This workout hasn't had a ticked set for over 3 hours.")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkIdle() }
        }
        .overlay(alignment: .top) {
            if let toast {
                Toast(text: toast)
                    .padding(.top, Space.xs)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { self.toast = nil }
            }
        }
        .animation(.snappy, value: toast)
        .task(id: toast) {
            guard toast != nil else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            toast = nil
        }
        .onAppear {
            // A summary that never showed (app closed in between) is skipped.
            session.lastSavedWorkoutId = nil
            if session.settings.onboardedAt == nil {
                onboarding = true
            } else if session.looksAbandoned {
                askIdle = true
            } else if session.bundle != nil {
                // Back from a closed app with a workout running: reopen it where it was.
                session.isPresented = true
            }
        }
    }
}

extension RootView {
    private func tabRoot<Content: View>(_ value: AppTab, @ViewBuilder _ content: () -> Content) -> some View {
        let selected = tab == value
        return NavigationStack { content() }
            .id(stackIDs[value, default: 0])
            .opacity(selected ? 1 : 0)
            .allowsHitTesting(selected)
            .accessibilityHidden(!selected)
            .zIndex(selected ? 1 : 0)
    }

    /// Tab bar: another tab switches to it; the tab you are on goes back to its first screen.
    /// Home always opens on its first screen.
    private func select(_ value: AppTab) {
        if tab == value || value == .home {
            stackIDs[value, default: 0] += 1
        } else {
            tab = value
        }
    }

    /// Opens a tab on its first screen.
    private func showRoot(_ value: AppTab) {
        stackIDs[value, default: 0] += 1
        tab = value
    }

    /// The + button: back to the running workout, else start one (empty or from a routine).
    private func plusTapped() {
        if session.bundle != nil {
            session.isPresented = true
        } else {
            startRoutines = ((try? session.db.routineSections()) ?? []).flatMap(\.routines)
            showStartMenu = true
        }
    }

    private func checkIdle() {
        guard session.looksAbandoned, !askIdle, !onboarding else { return }
        session.isPresented = false
        askIdle = true
    }
}

/// The bar above the tab bar while a workout runs and its screen is minimised.
struct ActiveWorkoutBar: ViewModifier {
    @Environment(WorkoutSession.self) private var session

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let bundle = session.bundle, !session.isPresented {
                Button {
                    session.isPresented = true
                } label: {
                    HStack(spacing: Space.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(bundle.workout.title.isEmpty ? String(localized: "Workout in progress") : bundle.workout.title)
                                .font(TypeScale.label)
                                .foregroundStyle(Palette.text)
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                Text(Format.duration(bundle.workout.elapsedSeconds(now: context.date)))
                                    .font(TypeScale.numeric)
                                    .foregroundStyle(Palette.textMuted)
                            }
                        }
                        Spacer()
                        if session.restEndsAt != nil {
                            Label("Resting", systemImage: "timer")
                                .font(TypeScale.sm)
                                .foregroundStyle(Palette.accentText)
                        }
                        Image(systemName: "chevron.up")
                            .foregroundStyle(Palette.textMuted)
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.vertical, Space.sm)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Layout.screenMargin)
                .padding(.bottom, Space.xs)
                .accessibilityLabel("Workout in progress. Open it.")
            }
        }
    }
}

extension View {
    func activeWorkoutBar() -> some View { modifier(ActiveWorkoutBar()) }
}
