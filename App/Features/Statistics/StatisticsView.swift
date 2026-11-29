import SwiftUI
import Charts

/// S20: totals, sets per muscle, sets per week and the exercises you do most.
struct StatisticsView: View {
    @Environment(WorkoutSession.self) private var session

    enum Period: String, CaseIterable {
        case month = "30 days", quarter = "3 months", year = "Year", all = "All time"
        var start: Date? {
            let c = Calendar.current
            switch self {
            case .month: return c.date(byAdding: .day, value: -30, to: Date())
            case .quarter: return c.date(byAdding: .month, value: -3, to: Date())
            case .year: return c.date(byAdding: .year, value: -1, to: Date())
            case .all: return nil
            }
        }
    }

    @State private var period: Period = .month
    @State private var entries: [StatsEntry] = []
    @State private var weekMuscle: Muscle?

    struct MuscleBar: Identifiable { let muscle: Muscle; let sets: Double; var id: Muscle { muscle } }
    struct WeekBar: Identifiable { let week: Date; let sets: Double; var id: Date { week } }
    struct TopExercise: Identifiable { let id: String; let title: String; let sessions: Int; let sets: Int }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if entries.isEmpty {
                    EmptyState(symbol: "chart.bar.xaxis", title: "No workouts in this period",
                               message: "Save a workout and your numbers show up here.")
                        .card()
                } else {
                    totals
                    musclesCard
                    weeksCard
                    topExercisesCard
                }
            }
            .padding(Layout.screenMargin)
        }
        .screenBackground()
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onChange(of: period) { _, _ in load() }
        .onChange(of: session.historyVersion) { _, _ in load() }
    }

    private func load() {
        entries = (try? session.db.statsEntries(since: period.start)) ?? []
    }

    // MARK: Totals

    private var totals: some View {
        var durations: [String: Int] = [:]
        for e in entries { durations[e.workoutId] = e.durationSeconds }
        let volume = entries.reduce(0) { $0 + $1.volumeKg }
        let sets = entries.reduce(0) { $0 + $1.sets }
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Space.sm) {
            StatTile(value: "\(durations.count)", label: "Workouts", boxed: true)
            StatTile(value: Format.workoutLength(durations.values.reduce(0, +)), label: "Time training", boxed: true)
            StatTile(value: Format.volume(volume, unit: session.settings.weightUnit), label: "Volume", boxed: true)
            StatTile(value: "\(sets)", label: "Sets", boxed: true)
        }
    }

    // MARK: Sets per muscle

    private var muscleBars: [MuscleBar] {
        var sets: [Muscle: Double] = [:]
        for e in entries {
            sets[e.primary, default: 0] += Double(e.sets)
            for m in e.secondary where m != e.primary { sets[m, default: 0] += Double(e.sets) / 2 }
        }
        return sets.map { MuscleBar(muscle: $0.key, sets: $0.value) }.sorted { $0.sets > $1.sets }
    }

    private var musclesCard: some View {
        let bars = muscleBars
        let total = bars.reduce(0) { $0 + $1.sets }
        return VStack(alignment: .leading, spacing: Space.sm) {
            SectionHeader(title: "Sets per muscle")
            Chart(bars) { bar in
                BarMark(x: .value("Sets", bar.sets), y: .value("Muscle", bar.muscle.displayName))
                    .foregroundStyle(Palette.accent)
                    .annotation(position: .trailing) {
                        Text("\(Format.number(bar.sets, maxDecimals: 1)) · \(Int((bar.sets / max(total, 1) * 100).rounded()))%")
                            .font(TypeScale.xs)
                            .foregroundStyle(Palette.textMuted)
                    }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(max(1, bars.count)) * 28 + 10)
            Text("Secondary muscles count half a set.")
                .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
        }
        .card()
    }

    // MARK: Sets per week

    private var weekBars: [WeekBar] {
        let calendar = session.settings.calendar
        var sets: [Date: Double] = [:]
        for e in entries {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: e.date)?.start else { continue }
            if let m = weekMuscle {
                if e.primary == m { sets[week, default: 0] += Double(e.sets) }
                else if e.secondary.contains(m) { sets[week, default: 0] += Double(e.sets) / 2 }
            } else {
                sets[week, default: 0] += Double(e.sets)
            }
        }
        return sets.map { WeekBar(week: $0.key, sets: $0.value) }.sorted { $0.week < $1.week }
    }

    private var weeksCard: some View {
        let bars = weekBars
        return VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                SectionHeader(title: "Sets per week")
                Menu {
                    Button("All muscles") { weekMuscle = nil }
                    ForEach(muscleBars.map(\.muscle), id: \.self) { m in
                        Button(m.displayName) { weekMuscle = m }
                    }
                } label: {
                    FilterChip(title: weekMuscle?.displayName ?? "All muscles", isSelected: weekMuscle != nil)
                }
            }
            if bars.isEmpty {
                Text("No sets for this muscle in the period.").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
            } else {
                Chart(bars) { bar in
                    BarMark(x: .value("Week", bar.week, unit: .weekOfYear), y: .value("Sets", bar.sets))
                        .foregroundStyle(Palette.accent)
                }
                .frame(height: 180)
                .accessibilityLabel("Sets per week")
            }
        }
        .card()
    }

    // MARK: Top exercises

    private var topExercisesCard: some View {
        var sessions: [String: Set<String>] = [:]
        var sets: [String: Int] = [:]
        var titles: [String: String] = [:]
        for e in entries {
            sessions[e.templateId, default: []].insert(e.workoutId)
            sets[e.templateId, default: 0] += e.sets
            titles[e.templateId] = e.title
        }
        let top = sessions.map { TopExercise(id: $0.key, title: titles[$0.key] ?? "", sessions: $0.value.count, sets: sets[$0.key] ?? 0) }
            .sorted { ($0.sessions, $0.sets) > ($1.sessions, $1.sets) }
            .prefix(8)
        return VStack(alignment: .leading, spacing: Space.sm) {
            SectionHeader(title: "Most done exercises")
            ForEach(Array(top)) { t in
                NavigationLink {
                    ExerciseDetailView(templateId: t.id)
                } label: {
                    HStack {
                        Text(t.title).font(TypeScale.base).foregroundStyle(Palette.text)
                        Spacer()
                        Text("\(t.sessions)× · \(t.sets) sets").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                        Image(systemName: "chevron.right").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                    }
                    .frame(minHeight: Layout.tapTargetMin)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }
}
