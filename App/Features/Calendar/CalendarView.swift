import SwiftUI

/// S18: training days month by month, the week streak, and logging a workout on a past day (F11).
struct CalendarView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var entries: [CalendarEntry] = []
    @State private var openWorkout: String?
    @State private var pickDay: DayChoice?
    @State private var logDay: Date?
    @State private var editSession: WorkoutSession?

    struct DayChoice: Identifiable {
        let day: Date
        let workouts: [CalendarEntry]
        var id: Date { day }
    }

    private var calendar: Calendar { session.settings.calendar }

    private var byDay: [Date: [CalendarEntry]] {
        Dictionary(grouping: entries) { calendar.startOfDay(for: $0.start) }
    }

    /// Months from the first workout (or this month) to now, newest first.
    private var months: [Date] {
        let now = calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        let first = entries.first.flatMap { calendar.dateInterval(of: .month, for: $0.start)?.start } ?? now
        var out: [Date] = []
        var cursor = now
        while cursor >= first {
            out.append(cursor)
            guard let previous = calendar.date(byAdding: .month, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return out
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Layout.cardGap) {
                header
                ForEach(months, id: \.self) { month in
                    monthCard(month)
                }
            }
            .padding(Layout.screenMargin)
        }
        .screenBackground()
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openWorkout) { id in WorkoutDetailView(workoutId: id) }
        .confirmationDialog(pickDay.map { $0.day.formatted(date: .complete, time: .omitted) } ?? "",
                            isPresented: Binding(get: { pickDay != nil }, set: { if !$0 { pickDay = nil } }),
                            titleVisibility: .visible, presenting: pickDay) { choice in
            ForEach(choice.workouts) { w in
                Button(w.title) { openWorkout = w.id }
            }
            Button("Log another workout this day") { logPast(choice.day) }
        }
        .confirmationDialog(logDay.map { "Log a workout on \($0.formatted(date: .complete, time: .omitted))?" } ?? "",
                            isPresented: Binding(get: { logDay != nil }, set: { if !$0 { logDay = nil } }),
                            titleVisibility: .visible, presenting: logDay) { day in
            Button("Log a workout") { logPast(day) }
        } message: { _ in
            Text("Add the exercises and tick the sets you did, then save.")
        }
        .fullScreenCover(item: $editSession, onDismiss: load) { edit in
            LiveWorkoutView(onFinished: {
                editSession = nil
                session.noteHistoryChanged()
            })
            .environment(edit)
        }
        .onAppear(perform: load)
        .onChange(of: session.historyVersion) { _, _ in load() }
    }

    private var header: some View {
        let streak = Streak.weeks(entries.map(\.start), calendar: calendar)
        let thisMonth = entries.filter { calendar.isDate($0.start, equalTo: Date(), toGranularity: .month) }.count
        return HStack(spacing: Space.xl) {
            StatTile(value: "\(streak)", label: streak == 1 ? "Week streak" : "Weeks streak")
            StatTile(value: "\(thisMonth)", label: "This month")
            StatTile(value: "\(entries.count)", label: "All time")
        }
        .card()
    }

    private func monthCard(_ month: Date) -> some View {
        let days = gridDays(for: month)
        let symbols = weekdaySymbols
        return VStack(alignment: .leading, spacing: Space.xs) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(TypeScale.label)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(TypeScale.xs).foregroundStyle(Palette.textMuted).frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day) } else { Color.clear.frame(height: Layout.tapTargetMin) }
                }
            }
        }
        .card()
    }

    private func dayCell(_ day: Date) -> some View {
        let workouts = byDay[day] ?? []
        let trained = !workouts.isEmpty
        let isToday = calendar.isDateInToday(day)
        let isFuture = day > Date()
        return Button {
            if workouts.count == 1 {
                openWorkout = workouts[0].id
            } else if workouts.count > 1 {
                pickDay = DayChoice(day: day, workouts: workouts)
            } else if !isFuture {
                logDay = day
            }
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(trained ? TypeScale.sm.weight(.bold) : TypeScale.sm)
                .foregroundStyle(trained ? Palette.onAccent : (isFuture ? Palette.textMuted : Palette.text))
                .frame(width: 34, height: 34)
                .background(Circle().fill(trained ? Palette.accent : Color.clear))
                .overlay(Circle().strokeBorder(isToday ? Palette.accent : Color.clear, lineWidth: 2))
                .frame(maxWidth: .infinity, minHeight: Layout.tapTargetMin)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(trained ? "\(workouts.count) workout\(workouts.count == 1 ? "" : "s")" : "Rest day")
    }

    /// Weekday initials starting from the user's first day of the week.
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// The month's days, padded with nils so the 1st falls under its weekday.
    private func gridDays(for month: Date) -> [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: month)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let days = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: leading) + days.map { Optional($0) }
    }

    private func load() {
        entries = (try? session.db.calendarEntries()) ?? []
    }

    private func logPast(_ day: Date) {
        guard let w = try? session.db.createPastWorkout(on: day, calendar: calendar) else { return }
        editSession = WorkoutSession(db: session.db, editing: w.id, deleteOnCancel: true)
    }
}
