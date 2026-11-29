import SwiftUI

enum AppTab: Hashable { case workout, history, profile }

/// The app shell: three tabs, the live workout as a full-screen cover, toasts on top.
struct RootView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var tab: AppTab = .workout
    @State private var toast: String?
    @State private var summary: TemplateRoute?

    var body: some View {
        @Bindable var session = session
        TabView(selection: $tab) {
            NavigationStack { WorkoutHomeView() }
                .tabItem { Label("Workout", systemImage: "figure.strengthtraining.traditional") }
                .tag(AppTab.workout)
            NavigationStack { HistoryListView() }
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(AppTab.history)
            NavigationStack { ProfileView() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(AppTab.profile)
        }
        .tint(Palette.accent)
        .preferredColorScheme(colorScheme)
        .fullScreenCover(isPresented: $session.isPresented, onDismiss: {
            // Just saved: show the summary (S15) once the workout screen is gone.
            if let id = session.lastSavedWorkoutId {
                session.lastSavedWorkoutId = nil
                summary = TemplateRoute(id: id)
            }
        }) {
            LiveWorkoutView(onFinished: { tab = .history })
                .environment(session)
        }
        .sheet(item: $summary) { route in
            WorkoutSummaryView(workoutId: route.id).environment(session)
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
            // Back from a closed app with a workout running: reopen it where it was.
            if session.bundle != nil { session.isPresented = true }
        }
    }
}

extension RootView {
    private var colorScheme: ColorScheme? {
        switch session.settings.theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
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
                            Text(bundle.workout.title.isEmpty ? "Workout in progress" : bundle.workout.title)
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
                                .foregroundStyle(Palette.accent)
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
