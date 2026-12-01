import SwiftUI

/// Profile tab: streak, body metrics (BMI, relative strength) and the way to every progress screen.
struct ProfileView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var workoutCount = 0
    @State private var streak = 0
    @State private var bodyWeight: Double?
    @State private var lifts: [LiftStrength] = []
    @State private var showPlates = false

    private var unit: WeightUnit { session.settings.weightUnit }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Layout.cardGap) {
                HeroCard {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(streak)").font(TypeScale.display)
                            Text(streak == 1 ? LocalizedStringKey("day streak") : LocalizedStringKey("days streak")).font(TypeScale.sm.weight(.semibold))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(workoutCount)").font(TypeScale.xl)
                            Text("workouts").font(TypeScale.sm.weight(.semibold))
                        }
                    }
                }
                .appear(0)

                metricsCard.appear(1)
                if !lifts.isEmpty { strengthCard.appear(2) }

                VStack(spacing: 0) {
                    link("Statistics", "chart.bar.xaxis") { StatisticsView() }
                    link("Recovery", "bolt.heart") { RecoveryView() }
                    link("Health Log", "figure.arms.open") { BodyView() }
                    link("Exercises and records", "trophy") { ExerciseListView() }
                    link("Calendar", "calendar") { CalendarView() }
                    Button { showPlates = true } label: {
                        HStack(spacing: Space.sm) {
                            Image(systemName: "circle.grid.2x1")
                                .font(TypeScale.base)
                                .foregroundStyle(Palette.accentText)
                                .frame(width: 28)
                                .accessibilityHidden(true)
                            Text("Plate calculator").font(TypeScale.base).foregroundStyle(Palette.text)
                            Spacer()
                        }
                        .frame(minHeight: Layout.tapTargetMin)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .card()
                .appear(3)

                VStack(spacing: 0) {
                    link("Personal details", "person.text.rectangle") { ProfileDetailsView() }
                    link("Settings", "gearshape") { SettingsView() }
                    link("Design gallery", "paintpalette") { DesignGalleryView() }
                }
                .card()
                .appear(4)

                Text("Forge \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Layout.screenMargin)
            .padding(.bottom, Space.xxl)
        }
        .screenBackground()
        .navigationTitle("Profile")
        .activeWorkoutBar()
        .onAppear(perform: load)
        .onChange(of: session.historyVersion) { _, _ in load() }
        .sheet(isPresented: $showPlates) {
            PlateCalculatorView(startKg: nil).environment(session)
        }
    }

    private func load() {
        workoutCount = (try? session.db.finishedWorkoutCount()) ?? 0
        streak = DailyStreak.current(((try? session.db.calendarEntries()) ?? []).map(\.start), calendar: session.settings.calendar)
        bodyWeight = try? session.db.latestBodyWeightKg()
        lifts = (try? session.db.topLifts()) ?? []
    }

    // MARK: Cards

    private var metricsCard: some View {
        let s = session.settings
        let bmi = bodyWeight.flatMap { w in s.heightCm.flatMap { BodyMetrics.bmi(weightKg: w, heightCm: $0) } }
        return VStack(alignment: .leading, spacing: Space.sm) {
            SectionHeader(title: "Body")
            HStack(spacing: Space.sm) {
                StatTile(value: s.age.map { "\($0)" } ?? "—", label: "Age", boxed: true)
                StatTile(value: s.heightCm.map { "\(Format.number($0, maxDecimals: 0)) cm" } ?? "—", label: "Height", boxed: true)
                StatTile(value: bodyWeight.map { Format.weight($0, unit: unit) } ?? "—", label: "Weight", boxed: true)
            }
            if let bmi {
                HStack {
                    Text("BMI").font(TypeScale.label).foregroundStyle(Palette.text)
                    Text(Format.number(bmi, maxDecimals: 1)).font(TypeScale.stat).foregroundStyle(Palette.text)
                    Spacer()
                    Text(BodyMetrics.bmiCategory(bmi)).font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Add your height in Personal details and your weight in Body to see your BMI.")
                    .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
            }
        }
        .card()
    }

    private var strengthCard: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            SectionHeader(title: "Relative strength")
            ForEach(lifts) { lift in
                HStack {
                    Text(lift.title).font(TypeScale.base).foregroundStyle(Palette.text).lineLimit(1)
                    Spacer()
                    Text(Format.weight(lift.oneRepMaxKg, unit: unit))
                        .font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                    if let bw = bodyWeight, let ratio = BodyMetrics.relativeStrength(oneRepMaxKg: lift.oneRepMaxKg, bodyWeightKg: bw) {
                        Text("\(Format.number(ratio, maxDecimals: 2))×")
                            .font(TypeScale.stat).foregroundStyle(Palette.accentText)
                            .frame(minWidth: 56, alignment: .trailing)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text(bodyWeight == nil ? LocalizedStringKey("Log your body weight to see each lift as a multiple of it.")
                                   : LocalizedStringKey("Estimated 1RM ÷ body weight."))
                .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
        }
        .card()
    }

    private func link<Destination: View>(_ title: LocalizedStringKey, _ symbol: String,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: Space.sm) {
                Image(systemName: symbol)
                    .font(TypeScale.base)
                    .foregroundStyle(Palette.accentText)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(title).font(TypeScale.base).foregroundStyle(Palette.text)
                Spacer()
                Image(systemName: "chevron.right").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
            }
            .frame(minHeight: Layout.tapTargetMin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Placeholder for screens of later milestones, so every route exists from day one.
struct ComingSoonView: View {
    let title: String
    let screenId: String

    var body: some View {
        EmptyState(symbol: "hammer",
                   title: "Not built yet",
                   message: "\(title) (\(screenId)) is planned in a later milestone. Your workouts are already being recorded for it.")
            .frame(maxHeight: .infinity)
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}
