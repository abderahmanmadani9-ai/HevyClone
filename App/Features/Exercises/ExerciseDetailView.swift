import SwiftUI
import Charts
import PhotosUI

/// S19: one exercise's picture, rank, progress chart, personal records and history.
struct ExerciseDetailView: View {
    let templateId: String
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    enum Pane: String, CaseIterable { case summary = "Summary", records = "Records", history = "History" }
    enum Period: String, CaseIterable {
        case threeMonths = "3 months", year = "Year", all = "All time"
        var start: Date? {
            switch self {
            case .threeMonths: return Calendar.current.date(byAdding: .month, value: -3, to: Date())
            case .year: return Calendar.current.date(byAdding: .year, value: -1, to: Date())
            case .all: return nil
            }
        }
    }

    @State private var stats: ExerciseStats?
    @State private var tab: Pane = .summary
    @State private var range: Period = .threeMonths
    @State private var metric: Metric?
    @State private var editing: CustomExerciseDraft?
    @State private var confirmDelete = false
    @State private var pinnedNote = ""
    @State private var missing = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoVersion = 0
    @State private var mediaFrame = 0
    @State private var rankBest: Double?

    var body: some View {
        ScrollView {
            if let stats {
                VStack(alignment: .leading, spacing: Layout.cardGap) {
                    header(stats)
                    Picker("View", selection: $tab) {
                        ForEach(Pane.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch tab {
                    case .summary: summary(stats)
                    case .records: records(stats)
                    case .history: history(stats)
                    }
                }
                .padding(.horizontal, Layout.screenMargin)
                .padding(.bottom, Space.xxl)
            } else if missing {
                EmptyState(symbol: "questionmark.circle", title: "Exercise not found", message: "It may have been deleted.")
            }
        }
        .screenBackground()
        .navigationTitle(stats?.template.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if stats?.template.isCustom == true {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Edit exercise", systemImage: "pencil") {
                            editing = try? session.db.customDraft(id: templateId)
                        }
                        Button("Delete exercise", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Exercise options")
                }
            }
        }
        .sheet(item: Binding(get: { editing.map { CustomRouteBox(draft: $0) } }, set: { editing = $0?.draft }),
               onDismiss: load) { box in
            CustomExerciseEditorView(original: box.draft).environment(session)
        }
        .confirmationDialog("Delete this exercise?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete exercise", role: .destructive) {
                try? session.db.deleteCustomExercise(id: templateId)
                dismiss()
            }
        } message: {
            Text("If you've logged it, it is hidden from the library but stays in your history.")
        }
        .onAppear(perform: load)
    }

    private struct CustomRouteBox: Identifiable {
        let draft: CustomExerciseDraft
        var id: String { draft.id ?? "new" }
    }

    private func load() {
        stats = try? session.db.exerciseStats(templateId: templateId)
        missing = stats == nil
        pinnedNote = stats?.template.pinnedNote ?? ""
        rankBest = stats?.template.isRanked == true ? (try? session.db.bestRankScore(templateId: templateId, excludingWorkout: nil)) : nil
        if let stats {
            let options = Metric.options(for: stats.template.type, mode: stats.template.weightInputMode)
            if metric == nil || !options.contains(metric!) { metric = options.first }
        }
    }

    // MARK: Header

    private func header(_ stats: ExerciseStats) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ExerciseMediaFrame(template: stats.template, frameIndex: mediaFrame)
                .id(photoVersion)
            if ExerciseMedia.frames(for: stats.template).count > 1 {
                Picker("Position", selection: $mediaFrame) {
                    Text("Start").tag(0)
                    Text("End").tag(1)
                }
                .pickerStyle(.segmented)
            }
            if stats.template.isRanked {
                rankRow
            }
            HStack {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(stats.template.imagePath == nil ? LocalizedStringKey("Use my own photo") : LocalizedStringKey("Change my photo"), systemImage: "camera")
                        .font(TypeScale.sm.weight(.semibold))
                }
                .tint(Palette.accentText)
                Spacer()
                if stats.template.imagePath != nil {
                    Button("Remove my photo", role: .destructive) {
                        try? session.db.setExercisePhoto(nil, forTemplate: templateId)
                        photoVersion += 1
                        load()
                    }
                    .font(TypeScale.sm)
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let file = try? ExercisePhotos.save(data, for: templateId) {
                        try? session.db.setExercisePhoto(file, forTemplate: templateId)
                        photoVersion += 1
                        load()
                    }
                    photoItem = nil
                }
            }
            Text(muscleLine(stats))
                .font(TypeScale.sm)
                .foregroundStyle(Palette.textMuted)
            HStack(spacing: Space.xs) {
                Image(systemName: "pin.fill").foregroundStyle(Palette.record).accessibilityHidden(true)
                TextField("Pinned note, shown every time you add it", text: $pinnedNote, axis: .vertical)
                    .font(TypeScale.sm)
                    .lineLimit(1...3)
                    .onSubmit(savePin)
                    .onChange(of: pinnedNote) { _, _ in savePin() }
            }
        }
        .card()
    }

    /// The exercise's rank from its best set ever, scored against the body weight of that workout.
    private var rankRow: some View {
        let rank = rankBest.flatMap { StrengthEngine.rank(score: $0) }
        return HStack(spacing: Space.sm) {
            RankBadge(rank: rank, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(rank?.label ?? String(localized: "Unranked"))
                    .font(TypeScale.label)
                    .foregroundStyle(rank?.tier.mainColor ?? Palette.textMuted)
                Text(rankBest.map { String(localized: "Score \(Int($0.rounded()))") } ?? String(localized: "Log a working set to get ranked."))
                    .font(TypeScale.xs)
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer()
        }
        .padding(.vertical, Space.xxs)
        .accessibilityElement(children: .combine)
    }

    private func savePin() {
        try? session.db.setPinnedNote(pinnedNote, forTemplate: templateId)
    }

    private func muscleLine(_ stats: ExerciseStats) -> String {
        let others = stats.secondary.map(\.displayName)
        let muscles = ([stats.template.primaryMuscle.displayName] + others).joined(separator: ", ")
        return "\(muscles) · \(stats.template.equipment.displayName) · \(stats.template.type.displayName)"
    }

    // MARK: Summary

    private func summary(_ stats: ExerciseStats) -> some View {
        let options = Metric.options(for: stats.template.type, mode: stats.template.weightInputMode)
        let current = metric ?? options.first ?? .heaviestWeight
        let points = chartPoints(stats, metric: current)
        return VStack(alignment: .leading, spacing: Space.sm) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(options, id: \.self) { m in
                        Button { metric = m } label: {
                            FilterChip(title: m.title, isSelected: m == current)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if points.isEmpty {
                EmptyState(symbol: "chart.xyaxis.line", title: "No data yet",
                           message: stats.sessions.isEmpty ? "Log this exercise to see your progress here."
                                                           : "Nothing in this period. Try a longer range.")
            } else {
                Chart(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value(current.title, p.value))
                        .foregroundStyle(Palette.accentText)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Date", p.date), y: .value(current.title, p.value))
                        .foregroundStyle(p.isRecord ? Palette.record : Palette.accent)
                        .symbolSize(p.isRecord ? 70 : 30)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxisLabel(current.unitLabel(session.settings))
                .frame(height: 220)
                .accessibilityLabel("\(current.title) over time")
                if let last = points.last {
                    Text("Latest: \(current.format(last.value, session.settings)) on \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(TypeScale.sm)
                        .foregroundStyle(Palette.textMuted)
                }
            }
            Picker("Period", selection: $range) {
                ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .card()
    }

    struct Point: Identifiable {
        let id: String
        let date: Date
        let value: Double
        let isRecord: Bool
    }

    private func chartPoints(_ stats: ExerciseStats, metric: Metric) -> [Point] {
        let recordWorkouts = Set(stats.events.filter { metric.recordKinds.contains($0.key.kind) }.map(\.workoutId))
        let from = range.start
        return stats.sessions.compactMap { s in
            if let from, s.date < from { return nil }
            guard let v = metric.value(of: s.sets.filter { $0.type != .warmup }, type: stats.template.type,
                                       profile: stats.template.loadProfile, bodyweightKg: s.bodyweightKg) else { return nil }
            return Point(id: s.workoutId, date: s.date, value: metric.display(v, session.settings),
                         isRecord: recordWorkouts.contains(s.workoutId))
        }
    }

    // MARK: Records

    private func records(_ stats: ExerciseStats) -> some View {
        let main = stats.bests.filter { $0.key.kind != .repMax }
            .sorted { RecordKind.allCases.firstIndex(of: $0.key.kind)! < RecordKind.allCases.firstIndex(of: $1.key.kind)! }
        let repMaxes = stats.bests.filter { $0.key.kind == .repMax }.sorted { $0.key.reps < $1.key.reps }
        return VStack(alignment: .leading, spacing: Layout.cardGap) {
            if main.isEmpty {
                EmptyState(symbol: "trophy", title: "No records yet",
                           message: "Your bests show up after your first session with this exercise.")
                    .card()
            } else {
                VStack(alignment: .leading, spacing: Space.sm) {
                    ForEach(main, id: \.key) { entry in
                        recordRow(title: entry.key.kind.title, value: formatRecord(entry.key.kind, entry.value.value),
                                  date: entry.value.date)
                    }
                }
                .card()
            }
            if !repMaxes.isEmpty {
                VStack(alignment: .leading, spacing: Space.sm) {
                    SectionHeader(title: "Best weight by reps")
                    ForEach(repMaxes, id: \.key) { entry in
                        recordRow(title: "\(entry.key.reps) rep\(entry.key.reps == 1 ? "" : "s")",
                                  value: Format.weight(entry.value.value, unit: session.settings.weightUnit),
                                  date: entry.value.date)
                    }
                }
                .card()
            }
        }
    }

    private func recordRow(title: String, value: String, date: Date) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(TypeScale.base).foregroundStyle(Palette.text)
                Text(date.formatted(date: .abbreviated, time: .omitted)).font(TypeScale.xs).foregroundStyle(Palette.textMuted)
            }
            Spacer()
            Text(value).font(TypeScale.numeric).foregroundStyle(Palette.text)
        }
        .accessibilityElement(children: .combine)
    }

    private func formatRecord(_ kind: RecordKind, _ value: Double) -> String {
        let s = session.settings
        switch kind {
        case .best1RM, .heaviestWeight, .repMax: return Format.weight(value, unit: s.weightUnit)
        case .bestSetVolume, .bestSessionVolume: return Format.volume(value, unit: s.weightUnit)
        case .mostReps, .mostSessionReps: return "\(Int(value)) reps"
        case .longestDuration: return Format.duration(Int(value))
        case .longestDistance: return "\(Format.number(s.distanceUnit.fromMetres(value))) \(s.distanceUnit.label)"
        }
    }

    // MARK: History

    private func history(_ stats: ExerciseStats) -> some View {
        VStack(alignment: .leading, spacing: Layout.cardGap) {
            if stats.sessions.isEmpty {
                EmptyState(symbol: "clock", title: "Not logged yet", message: "Sessions with this exercise show up here.")
                    .card()
            }
            ForEach(stats.sessions.reversed()) { s in
                NavigationLink {
                    WorkoutDetailView(workoutId: s.workoutId)
                } label: {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(s.title).font(TypeScale.label).foregroundStyle(Palette.text)
                        Text(s.date.formatted(date: .abbreviated, time: .shortened))
                            .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                        ForEach(s.sets) { set in
                            Text(SetDescription.text(set, type: stats.template.type, settings: session.settings, mode: stats.template.weightInputMode))
                                .font(TypeScale.numeric)
                                .foregroundStyle(set.type == .warmup ? Palette.textMuted : Palette.text)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// What the chart can show for an exercise.
enum Metric: Hashable {
    case heaviestWeight, oneRepMax, bestSetVolume, sessionVolume, mostReps, sessionReps, bestTime, distance

    static func options(for type: ExerciseType, mode: WeightInputMode = .total) -> [Metric] {
        if mode == .bodyweightPlusAdded && type.fields.contains(.reps) {
            return [.oneRepMax, .mostReps, .heaviestWeight, .sessionReps]
        }
        switch type {
        case .weightReps: return [.heaviestWeight, .oneRepMax, .bestSetVolume, .sessionVolume]
        case .repsOnly, .bodyweightReps, .bodyweightAssistedReps: return [.mostReps, .sessionReps]
        case .duration: return [.bestTime]
        case .weightDuration: return [.heaviestWeight, .bestTime]
        case .distanceDuration: return [.distance, .bestTime]
        case .shortDistanceWeight: return [.heaviestWeight, .distance]
        }
    }

    var title: String {
        switch self {
        case .heaviestWeight: return String(localized: "Heaviest weight")
        case .oneRepMax: return String(localized: "Estimated 1RM")
        case .bestSetVolume: return String(localized: "Best set volume")
        case .sessionVolume: return String(localized: "Session volume")
        case .mostReps: return String(localized: "Most reps")
        case .sessionReps: return String(localized: "Total reps")
        case .bestTime: return String(localized: "Best time")
        case .distance: return String(localized: "Distance")
        }
    }

    var recordKinds: [RecordKind] {
        switch self {
        case .heaviestWeight: return [.heaviestWeight]
        case .oneRepMax: return [.best1RM]
        case .bestSetVolume: return [.bestSetVolume]
        case .sessionVolume: return [.bestSessionVolume]
        case .mostReps: return [.mostReps]
        case .sessionReps: return [.mostSessionReps]
        case .bestTime: return [.longestDuration]
        case .distance: return [.longestDistance]
        }
    }

    /// The session's value in storage units (kg, reps, seconds, metres), or nil if it has none.
    /// 1RM and volumes use the effective load (per hand × 2, body weight + added load).
    func value(of sets: [WorkoutSet], type: ExerciseType, profile: LoadProfile = .total,
               bodyweightKg: Double? = nil) -> Double? {
        func maxOf(_ f: (WorkoutSet) -> Double?) -> Double? { sets.compactMap(f).max() }
        func load(_ s: WorkoutSet) -> Double? {
            guard let l = StrengthEngine.effectiveLoad(weightKg: s.weightKg, profile: profile, bodyweightKg: bodyweightKg),
                  l > 0 else { return nil }
            return l
        }
        switch self {
        case .heaviestWeight: return maxOf { ($0.weightKg ?? 0) > 0 ? $0.weightKg : nil }
        case .oneRepMax: return maxOf { s in
                guard let l = load(s), let r = s.reps else { return nil }
                return Metrics.estimatedOneRepMax(weightKg: l, reps: r, rir: StrengthEngine.rir(fromRPE: s.rpe))
            }
        case .bestSetVolume: return maxOf { s in
                guard let l = load(s), let r = s.reps, r > 0 else { return nil }
                return l * Double(r)
            }
        case .sessionVolume:
            let v = sets.reduce(0.0) { acc, s in
                guard let l = load(s), let r = s.reps, r > 0 else { return acc }
                return acc + l * Double(r)
            }
            return v > 0 ? v : nil
        case .mostReps: return maxOf { $0.reps.map(Double.init) }
        case .sessionReps:
            let total = sets.compactMap(\.reps).reduce(0, +)
            return total > 0 ? Double(total) : nil
        case .bestTime: return maxOf { $0.durationS.map(Double.init) }
        case .distance: return maxOf { $0.distanceM }
        }
    }

    func display(_ v: Double, _ s: AppSettings) -> Double {
        switch self {
        case .heaviestWeight, .oneRepMax, .bestSetVolume, .sessionVolume: return s.weightUnit.fromKg(v)
        case .distance: return s.distanceUnit.fromMetres(v)
        case .bestTime: return v / 60
        default: return v
        }
    }

    func unitLabel(_ s: AppSettings) -> String {
        switch self {
        case .heaviestWeight, .oneRepMax, .bestSetVolume, .sessionVolume: return s.weightUnit.label
        case .distance: return s.distanceUnit.label
        case .bestTime: return "min"
        default: return "reps"
        }
    }

    /// Formats a value already converted by `display`.
    func format(_ shown: Double, _ s: AppSettings) -> String {
        switch self {
        case .bestTime: return Format.duration(Int((shown * 60).rounded()))
        default: return "\(Format.number(shown, maxDecimals: 1)) \(unitLabel(s))"
        }
    }
}

/// "100 kg × 5", "1:30", "W 40 kg × 10" for read-only set lists.
enum SetDescription {
    static func text(_ s: WorkoutSet, type: ExerciseType, settings: AppSettings, mode: WeightInputMode = .total) -> String {
        var parts: [String] = []
        for field in type.fields {
            switch field {
            case .weight:
                if let kg = s.weightKg {
                    let sign = mode == .bodyweightPlusAdded ? (kg > 0 ? "+" : kg < 0 ? "−" : "") : (type.isAssisted ? "−" : "")
                    parts.append(sign + Format.weight(abs(kg), unit: settings.weightUnit))
                }
            case .reps:
                if let r = s.reps { parts.append("\(r) reps") }
            case .distance:
                if let m = s.distanceM {
                    parts.append(type.usesLongDistance
                                 ? "\(Format.number(settings.distanceUnit.fromMetres(m))) \(settings.distanceUnit.label)"
                                 : "\(Format.number(m, maxDecimals: 0)) m")
                }
            case .duration:
                if let d = s.durationS { parts.append(Format.duration(d)) }
            }
        }
        let prefix: String
        switch s.type {
        case .warmup: prefix = "W  "
        case .failure: prefix = "F  "
        case .dropset: prefix = "D  "
        case .normal: prefix = ""
        }
        return prefix + parts.joined(separator: " × ")
    }
}
