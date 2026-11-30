import SwiftUI
import Charts

/// Which features would be paid in a future commercial version. Everything is on in this personal build;
/// the tier only drives the small "PRO" mark, so the line is drawn in one place.
enum Feature: CaseIterable {
    case heatmap, recovery, overload, relativeStrength, bodyTracking, advancedStats

    enum Tier { case free, premium }
    var tier: Tier { .premium }
    var isEnabled: Bool { true }
}

struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 10, weight: .heavy).width(.condensed))
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Palette.accent, in: Capsule())
            .accessibilityLabel("Premium feature")
    }
}

/// S21: body weight and measurements over time.
struct BodyView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var entries: [BodyMeasurement] = []
    @State private var editing: BodyMeasurement?
    @State private var period = 30

    private var unit: WeightUnit { session.settings.weightUnit }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                Button {
                    editing = entries.first { $0.date == BodyMeasurement.key(for: Date()) }
                        ?? BodyMeasurement(date: BodyMeasurement.key(for: Date()))
                } label: {
                    Label("Log today's weight", systemImage: "plus")
                }
                .buttonStyle(.app(.primary, size: .lg, fullWidth: true))

                weightCard
                if !entries.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        SectionHeader(title: "Entries")
                        ForEach(entries) { e in
                            Button { editing = e } label: {
                                HStack {
                                    Text(e.day.formatted(date: .abbreviated, time: .omitted))
                                        .font(TypeScale.base).foregroundStyle(Palette.text)
                                    Spacer()
                                    if let fat = e.fatPercent {
                                        Text("\(Format.number(fat, maxDecimals: 1)) %").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                                    }
                                    Text(e.weightKg.map { Format.weight($0, unit: unit) } ?? "—")
                                        .font(TypeScale.numeric).foregroundStyle(Palette.text)
                                    Image(systemName: "chevron.right").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                                }
                                .frame(minHeight: Layout.tapTargetMin)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .card()
                }
            }
            .padding(Layout.screenMargin)
        }
        .screenBackground()
        .navigationTitle("Body")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing, onDismiss: load) { entry in
            MeasurementEditor(original: entry).environment(session)
        }
        .onAppear(perform: load)
    }

    private func load() { entries = (try? session.db.measurements()) ?? [] }

    private var points: [BodyMeasurement] {
        let from = Calendar.current.date(byAdding: .day, value: -period, to: Date()) ?? .distantPast
        return Array(entries.filter { $0.weightKg != nil && (period == 0 || $0.day >= from) }.reversed())
    }

    private var weightCard: some View {
        let pts = points
        let change = (pts.last?.weightKg).flatMap { last in pts.first?.weightKg.map { last - $0 } }
        return VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                SectionHeader(title: "Body weight")
                if let change, pts.count > 1 {
                    Text("\(change >= 0 ? "+" : "−")\(Format.weight(abs(change), unit: unit))")
                        .font(TypeScale.sm.weight(.semibold))
                        .foregroundStyle(Palette.textMuted)
                }
            }
            if pts.isEmpty {
                Text("Log your weight to see the curve. It also feeds your BMI and relative strength.")
                    .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
            } else {
                Chart(pts) { e in
                    LineMark(x: .value("Date", e.day), y: .value("Weight", unit.fromKg(e.weightKg ?? 0)))
                        .foregroundStyle(Palette.accent)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Date", e.day), y: .value("Weight", unit.fromKg(e.weightKg ?? 0)))
                        .foregroundStyle(Palette.accent)
                        .symbolSize(24)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 180)
            }
            PeriodPicker(days: $period)
        }
        .card()
    }
}

/// 7 / 30 / 90 days / all (0).
struct PeriodPicker: View {
    @Binding var days: Int
    var options: [Int] = [7, 30, 90, 0]

    var body: some View {
        Picker("Period", selection: $days) {
            ForEach(options, id: \.self) { d in
                Text(d == 0 ? String(localized: "All") : String(localized: "\(d) days")).tag(d)
            }
        }
        .pickerStyle(.segmented)
    }
}

/// Add or edit one day's measurements.
struct MeasurementEditor: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let original: BodyMeasurement
    @State private var entry = BodyMeasurement(date: "")
    @State private var day = Date()
    @State private var loaded = false

    private var unit: WeightUnit { session.settings.weightUnit }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Day", selection: $day, in: ...Date(), displayedComponents: .date)
                Section("Weight and body fat") {
                    row("Weight (\(unit.label))", entry.weightKg.map(unit.fromKg)) { entry.weightKg = $0.map(unit.toKg) }
                    row("Body fat (%)", entry.fatPercent) { entry.fatPercent = $0 }
                }
                Section("Measurements (cm)") {
                    row("Waist", entry.waistCm) { entry.waistCm = $0 }
                    row("Chest", entry.chestCm) { entry.chestCm = $0 }
                    row("Hips", entry.hipsCm) { entry.hipsCm = $0 }
                    row("Arm", entry.leftBicepCm) { entry.leftBicepCm = $0 }
                    row("Thigh", entry.leftThighCm) { entry.leftThighCm = $0 }
                }
                if (try? session.db.measurements().contains { $0.date == original.date }) == true {
                    Section {
                        Button("Delete this entry", role: .destructive) {
                            try? session.db.deleteMeasurement(date: original.date)
                            dismiss()
                        }
                    }
                }
            }
            .tint(Palette.accent)
            .navigationTitle("Body")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                entry = original
                day = original.day
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: Double?, set: @escaping (Double?) -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            ValueField(value: value, hint: "—", label: "", format: { Format.number($0, maxDecimals: 1) },
                       parse: Format.parseNumber, onChange: set)
        }
    }

    private func save() {
        var e = entry
        let newKey = BodyMeasurement.key(for: day)
        if newKey != original.date { try? session.db.deleteMeasurement(date: original.date) }
        e.date = newKey
        try? session.db.saveMeasurement(e)
        session.noteHistoryChanged()
        dismiss()
    }
}

/// Height, age and sex for BMI and the profile.
struct ProfileDetailsView: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Height (cm)")
                    Spacer()
                    ValueField(value: session.settings.heightCm, hint: "175", label: "Height in centimetres",
                               format: { Format.number($0, maxDecimals: 0) }, parse: Format.parseNumber) { v in
                        update { $0.heightCm = v.flatMap { (50...260).contains($0) ? $0 : nil } }
                    }
                }
                Picker("Year of birth", selection: Binding(
                    get: { session.settings.birthYear ?? 0 },
                    set: { y in update { $0.birthYear = y == 0 ? nil : y } })) {
                    Text("Not set").tag(0)
                    ForEach((1940...Calendar.current.component(.year, from: Date()) - 10).reversed(), id: \.self) { y in
                        Text(String(y)).tag(y)
                    }
                }
                Picker("Sex", selection: Binding(
                    get: { session.settings.sex },
                    set: { s in update { $0.sex = s } })) {
                    Text("Not set").tag(Sex?.none)
                    Text("Male").tag(Sex?.some(.male))
                    Text("Female").tag(Sex?.some(.female))
                    Text("Other").tag(Sex?.some(.other))
                }
            } footer: {
                Text("Used for your BMI and profile. Your weight comes from your latest body entry. Stored only on this iPhone.")
            }
        }
        .tint(Palette.accent)
        .navigationTitle("Personal details")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func update(_ change: (inout AppSettings) -> Void) {
        var s = session.settings
        change(&s)
        session.updateSettings(s)
    }
}

/// Muscle recovery estimate from the last 7 days of training.
struct RecoveryView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var statuses: [Recovery.Status] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack { SectionHeader(title: "Fatigue right now"); ProBadge() }
                    MuscleHeatmap(values: Dictionary(uniqueKeysWithValues: statuses.map { ($0.muscle, 1 - $0.recovered) }),
                                  tint: Palette.danger)
                        .frame(height: 260)
                }
                .card()
                VStack(alignment: .leading, spacing: Space.sm) {
                    SectionHeader(title: "Muscles")
                    if statuses.isEmpty {
                        Text("Everything is recovered. Good day to train anything.")
                            .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                    }
                    ForEach(statuses) { s in
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            HStack {
                                Text(s.muscle.displayName).font(TypeScale.base).foregroundStyle(Palette.text)
                                Spacer()
                                Text(s.hoursToReady < 1 ? String(localized: "Ready")
                                     : String(localized: "Ready in \(Int(s.hoursToReady.rounded(.up))) h"))
                                    .font(TypeScale.sm.weight(.semibold))
                                    .foregroundStyle(s.hoursToReady < 1 ? Palette.success : Palette.warning)
                            }
                            ProgressView(value: s.recovered)
                                .tint(s.recovered >= 0.8 ? Palette.success : (s.recovered >= 0.5 ? Palette.warning : Palette.danger))
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("An estimate from your sets of the last 7 days (other muscles count half). Big muscles recover slower. Not medical advice.")
                        .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                }
                .card()
            }
            .padding(Layout.screenMargin)
        }
        .screenBackground()
        .navigationTitle("Recovery")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { statuses = Recovery.status((try? session.db.recoveryLoads()) ?? []) }
    }
}
