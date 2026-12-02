import SwiftUI

/// Identifies a routine draft shown in the editor sheet.
struct DraftRoute: Identifiable {
    let id = UUID()
    let draft: RoutineDraft
}

/// Home (S02): start a workout, streak, level and quests, the last workout, and the routines in their folders (S24).
struct WorkoutHomeView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var sections: [FolderSection] = []
    @State private var collapsed: Set<String> = []
    @State private var editing: DraftRoute?
    @State private var pendingStart: PendingStart?
    @State private var pendingDelete: Routine?
    @State private var folderPrompt: FolderPrompt?
    @State private var folderName = ""
    @State private var loadError: String?
    @State private var streak = 0
    @State private var thisWeek = 0
    @State private var progress: PlayerProgress = .empty
    @State private var lastWorkout: WorkoutCard?
    @State private var routinesMessage: String?

    enum PendingStart: Identifiable {
        case empty, routine(String)
        var id: String { if case .routine(let r) = self { return r }; return "empty" }
    }

    struct FolderPrompt: Identifiable {
        let id = UUID()
        let folder: RoutineFolder?   // nil: create
    }

    private var hasRoutines: Bool { sections.contains { !$0.routines.isEmpty } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                HeroCard {
                    VStack(alignment: .leading, spacing: Space.sm) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(thisWeek)").font(TypeScale.display)
                                Text(thisWeek == 1 ? LocalizedStringKey("workout this week") : LocalizedStringKey("workouts this week"))
                                    .font(TypeScale.sm.weight(.semibold))
                            }
                            Spacer()
                            if streak > 0 {
                                Label("\(streak)", systemImage: "flame.fill")
                                    .font(TypeScale.lg)
                                    .accessibilityLabel(String(localized: "\(streak) days streak"))
                            }
                        }
                        Button {
                            begin(.empty)
                        } label: {
                            Label("Start an empty workout", systemImage: "plus")
                                .font(TypeScale.label)
                                .foregroundStyle(Palette.accent)
                                .frame(maxWidth: .infinity, minHeight: Layout.controlLg)
                                .background(Palette.bg, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .appear(0)

                if let bundle = session.bundle {
                    runningCard(bundle)
                }

                QuestsCard(progress: progress)
                    .appear(1)

                if let last = lastWorkout {
                    NavigationLink {
                        WorkoutDetailView(workoutId: last.id)
                    } label: {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text("Last workout").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                            HStack {
                                Text(last.title).font(TypeScale.label).foregroundStyle(Palette.text)
                                Spacer()
                                Text(last.startTime.formatted(date: .abbreviated, time: .omitted))
                                    .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                            }
                            Text("\(Format.workoutLength(last.durationSeconds)) · \(Format.volume(last.volumeKg, unit: session.settings.weightUnit)) · \(last.setCount) sets")
                                .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                            if !last.exerciseNames.isEmpty {
                                Text(last.exerciseNames.prefix(4).joined(separator: ", "))
                                    .font(TypeScale.xs).foregroundStyle(Palette.textMuted).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    SectionHeader(title: "Routines")
                    Menu {
                        Button("New routine", systemImage: "list.bullet.rectangle") { editing = DraftRoute(draft: RoutineDraft()) }
                        Button("New folder", systemImage: "folder.badge.plus") { folderName = ""; folderPrompt = FolderPrompt(folder: nil) }
                        Button("Create routines from my history", systemImage: "wand.and.stars") { createRoutinesFromHistory() }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(TypeScale.lg)
                            .foregroundStyle(Palette.accentText)
                            .frame(width: Layout.tapTargetMin, height: Layout.tapTargetMin)
                    }
                    .accessibilityLabel("New routine or folder")
                }
                .padding(.top, Space.md)

                if let loadError {
                    Text(loadError).font(TypeScale.sm).foregroundStyle(Palette.danger)
                }

                if !hasRoutines && sections.count <= 1 {
                    EmptyState(symbol: "list.bullet.rectangle",
                               title: "No routines yet",
                               message: "Save the workouts you repeat, then start them in one tap.",
                               actionTitle: "Create a routine") { editing = DraftRoute(draft: RoutineDraft()) }
                        .card()
                    Button {
                        createRoutinesFromHistory()
                    } label: {
                        Label("Create routines from my history", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.app(.tinted, fullWidth: true))
                } else {
                    ForEach(sections) { section in
                        folderSection(section)
                    }
                }
            }
            .padding(.horizontal, Layout.screenMargin)
            .padding(.bottom, Space.xxl)
        }
        .screenBackground()
        .navigationTitle("Home")
        .alert("Routines", isPresented: Binding(get: { routinesMessage != nil }, set: { if !$0 { routinesMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(routinesMessage ?? "")
        }
        .activeWorkoutBar()
        .onAppear(perform: load)
        .onChange(of: session.historyVersion) { _, _ in load() }
        .sheet(item: $editing, onDismiss: load) { route in
            RoutineEditorView(original: route.draft).environment(session)
        }
        .confirmationDialog("A workout is already running", isPresented: Binding(
            get: { pendingStart != nil }, set: { if !$0 { pendingStart = nil } }),
            titleVisibility: .visible, presenting: pendingStart) { start in
            Button("Resume it") { session.isPresented = true }
            Button("Discard it and start this one", role: .destructive) {
                session.discard()
                run(start)
            }
        }
        .confirmationDialog("Delete this routine?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible, presenting: pendingDelete) { routine in
            Button("Delete \(routine.title)", role: .destructive) {
                perform { try session.db.deleteRoutine(id: routine.id) }
            }
        } message: { _ in
            Text("Workouts you did with it stay in your history.")
        }
        .alert(folderPrompt?.folder == nil ? "New folder" : "Rename folder", isPresented: Binding(
            get: { folderPrompt != nil }, set: { if !$0 { folderPrompt = nil } })) {
            TextField("Folder name", text: $folderName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let prompt = folderPrompt
                perform {
                    if let f = prompt?.folder {
                        try session.db.renameFolder(id: f.id, title: folderName)
                    } else {
                        try session.db.createFolder(title: folderName)
                    }
                }
            }
        }
    }

    // MARK: Parts

    private func folderSection(_ section: FolderSection) -> some View {
        let isCollapsed = collapsed.contains(section.id)
        return VStack(alignment: .leading, spacing: Space.xs) {
            if let folder = section.folder {
                HStack {
                    Button {
                        if isCollapsed { collapsed.remove(section.id) } else { collapsed.insert(section.id) }
                    } label: {
                        HStack(spacing: Space.xs) {
                            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                .font(TypeScale.xs)
                            Text(folder.title).font(TypeScale.label)
                            Text("\(section.routines.count)").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                        }
                        .foregroundStyle(Palette.text)
                        .frame(minHeight: Layout.tapTargetMin)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(isCollapsed ? "Collapsed" : "Expanded")
                    Spacer()
                    Menu {
                        Button("Rename", systemImage: "pencil") { folderName = folder.title; folderPrompt = FolderPrompt(folder: folder) }
                        Button("Move up", systemImage: "arrow.up") { perform { try session.db.moveFolder(id: folder.id, by: -1) } }
                        Button("Move down", systemImage: "arrow.down") { perform { try session.db.moveFolder(id: folder.id, by: 1) } }
                        Button("Delete folder", systemImage: "trash", role: .destructive) {
                            perform { try session.db.deleteFolder(id: folder.id) }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(Palette.textMuted)
                            .frame(width: Layout.tapTargetMin, height: Layout.tapTargetMin)
                    }
                    .accessibilityLabel("Options for folder \(folder.title)")
                }
            }
            if !isCollapsed {
                if section.routines.isEmpty, section.folder != nil {
                    Text("No routines in this folder. Move one here from its menu.")
                        .font(TypeScale.sm)
                        .foregroundStyle(Palette.textMuted)
                        .padding(.bottom, Space.xs)
                }
                ForEach(section.routines) { card in
                    routineCard(card)
                }
            }
        }
    }

    private func routineCard(_ card: RoutineCard) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(card.routine.title)
                    .font(TypeScale.label)
                    .foregroundStyle(Palette.text)
                    .lineLimit(2)
                Spacer()
                Menu {
                    Button("Edit routine", systemImage: "pencil") { edit(card.routine.id) }
                    Button("Move up", systemImage: "arrow.up") { perform { try session.db.moveRoutine(id: card.routine.id, by: -1) } }
                    Button("Move down", systemImage: "arrow.down") { perform { try session.db.moveRoutine(id: card.routine.id, by: 1) } }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        perform { try session.db.duplicateRoutine(id: card.routine.id) }
                    }
                    Menu("Move to folder") {
                        Button("No folder") { move(card.routine.id, to: nil) }
                        ForEach(sections.compactMap(\.folder)) { f in
                            Button(f.title) { move(card.routine.id, to: f.id) }
                        }
                    }
                    Divider()
                    Button("Delete routine", systemImage: "trash", role: .destructive) { pendingDelete = card.routine }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(TypeScale.label)
                        .foregroundStyle(Palette.textMuted)
                        .frame(width: Layout.tapTargetMin, height: Layout.tapTargetMin)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Options for \(card.routine.title)")
            }
            if let last = card.lastDone {
                Label("Last done \(last.formatted(.relative(presentation: .named)))", systemImage: "clock")
                    .font(TypeScale.xs)
                    .foregroundStyle(Palette.textMuted)
            }
            if !card.exerciseNames.isEmpty {
                Text(card.exerciseNames.joined(separator: ", "))
                    .font(TypeScale.sm)
                    .foregroundStyle(Palette.textMuted)
                    .lineLimit(2)
            }
            Button("Start routine") { begin(.routine(card.routine.id)) }
                .buttonStyle(.app(.primary, size: .md, fullWidth: true))
        }
        .card()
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

    // MARK: Actions

    private func load() {
        let dates = ((try? session.db.calendarEntries()) ?? []).map(\.start)
        streak = DailyStreak.current(dates, calendar: session.settings.calendar)
        progress = (try? session.db.playerProgress(calendar: session.settings.calendar)) ?? .empty
        lastWorkout = (try? session.db.finishedWorkouts(limit: 1))?.first
        thisWeek = dates.filter { session.settings.calendar.isDate($0, equalTo: Date(), toGranularity: .weekOfYear) }.count
        do {
            sections = try session.db.routineSections()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    /// One routine per workout name that comes back at least twice in history (built from the latest one).
    private func createRoutinesFromHistory() {
        do {
            let n = try session.db.createRoutinesFromHistory()
            routinesMessage = n == 0
                ? String(localized: "No new routine: no workout name comes back at least twice, or its routine already exists.")
                : String(localized: "\(n) routines created from your history.")
            session.noteHistoryChanged()
            load()
        } catch {
            routinesMessage = error.localizedDescription
        }
    }

    private func begin(_ start: PendingStart) {
        if session.bundle != nil { pendingStart = start } else { run(start) }
    }

    private func run(_ start: PendingStart) {
        switch start {
        case .empty: session.startEmptyWorkout()
        case .routine(let id): session.startRoutine(id)
        }
    }

    private func edit(_ routineId: String) {
        if let draft = try? session.db.routineDraft(id: routineId) {
            editing = DraftRoute(draft: draft)
        }
    }

    private func move(_ routineId: String, to folderId: String?) {
        perform { try session.db.moveRoutine(id: routineId, toFolder: folderId) }
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            load()
        } catch {
            loadError = error.localizedDescription
        }
    }
}
