import SwiftUI

/// Every primitive in its states, for checking the design system on a real phone
/// (the app is always dark). Reached from Profile.
struct DesignGalleryView: View {
    @State private var toggled = false
    @State private var pill = 0
    @State private var muscle: RankMuscle?

    private static let sample = WorkoutSet(id: "g1", workoutExerciseId: "g", position: 0, type: .normal,
                                           weightKg: 100, reps: 5, completed: true)
    private static let empty = WorkoutSet(id: "g2", workoutExerciseId: "g", position: 1)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.lg) {
                SectionHeader(title: "Buttons")
                VStack(spacing: Space.xs) {
                    Button("Primary large") {}.buttonStyle(.app(.primary, size: .lg, fullWidth: true))
                    HStack {
                        Button("Secondary") {}.buttonStyle(.app(.secondary))
                        Button("Ghost") {}.buttonStyle(.app(.ghost))
                        Button("Delete") {}.buttonStyle(.app(.destructive))
                    }
                    HStack {
                        Button("Small") {}.buttonStyle(.app(.primary, size: .sm))
                        Button("Disabled") {}.buttonStyle(.app(.primary)).disabled(true)
                        Button("Remove") {}.buttonStyle(.app(.destructiveGhost))
                    }
                    Button("Add set") {}.buttonStyle(.app(.tinted, fullWidth: true))
                }
                .card()

                SectionHeader(title: "Set rows")
                VStack(spacing: Space.xxs) {
                    ForEach(SetType.allCases, id: \.self) { type in
                        HStack {
                            SetTypeChip(type: type, number: 1)
                            Text(type.menuTitle).font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                            Spacer()
                            SetCheckbox(isOn: type == .normal)
                        }
                    }
                    SetRowView(set: Self.sample, number: 1, exerciseType: .weightReps, previous: Self.sample,
                               suggestion: Self.sample, weightUnit: .kg, distanceUnit: .km,
                               onChange: { _ in }, onToggle: {}, onType: { _ in }, onDelete: {})
                    SetRowView(set: Self.empty, number: 2, exerciseType: .weightReps, previous: Self.sample,
                               suggestion: Self.sample, weightUnit: .kg, distanceUnit: .km,
                               onChange: { _ in }, onToggle: {}, onType: { _ in }, onDelete: {})
                }
                .card()

                SectionHeader(title: "Stats, chips, badges")
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack(spacing: Space.xl) {
                        StatTile(value: "42:10", label: "Duration")
                        StatTile(value: "4 820 kg", label: "Volume")
                        StatTile(value: "11", label: "Sets")
                    }
                    HStack {
                        FilterChip(title: "Barbell", isSelected: true, showsClear: true)
                        FilterChip(title: "Any muscle")
                    }
                    HStack {
                        RecordBadge(label: "1RM")
                        RecordBadge(label: "Volume")
                    }
                    Toggle("Toggle", isOn: $toggled).tint(Palette.accent)
                }
                .card()

                SectionHeader(title: "Ranks")
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack(spacing: Space.xs) {
                        RankPill(title: "Your Rank", isSelected: pill == 0) { pill = 0 }
                        RankPill(title: "Bodygraph", isSelected: pill == 1) { pill = 1 }
                        RankPill(title: "Calculator", isSelected: pill == 2) { pill = 2 }
                    }
                    RankBanner(rank: StrengthEngine.rank(score: 487), score: 487)
                    HStack(spacing: Space.xs) {
                        ForEach(RankTier.allCases) { tier in
                            RankBadge(rank: Rank(tier: tier, division: tier == .olympian ? nil : .two, lp: 40), size: 30)
                        }
                    }
                    RankBadge(rank: nil, size: 30)
                    HStack(spacing: Space.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Muscles ranked").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                            Text("9/16").font(TypeScale.stat).foregroundStyle(Palette.text)
                        }
                        .tierCard(RankTier.gold.borderColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Best lift").font(TypeScale.sm).foregroundStyle(Palette.textMuted)
                            Text("Diamond I").font(TypeScale.stat).foregroundStyle(Palette.text)
                        }
                        .tierCard(RankTier.gold.borderColor)
                    }
                    XPBar(fraction: 0.62).frame(height: 6)
                    RankedBodygraph(muscleScores: [.chest: 487, .quads: 640, .abs: 820, .lats: 350], selected: $muscle)
                        .frame(height: 220)
                    HStack {
                        Spacer()
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundStyle(Palette.onAccent)
                            .frame(width: 48, height: 48)
                            .background(RoundedHexagon().fill(Palette.accent))
                        Spacer()
                    }
                }
                .card()

                SectionHeader(title: "Feedback")
                Toast(text: "Workout saved")
                Toast(text: "New record: 1RM 105 kg", symbol: "trophy.fill", tint: Palette.record)
                EmptyState(symbol: "clock.arrow.circlepath", title: "Nothing logged yet",
                           message: "Finished workouts show up here.", actionTitle: "Start a workout") {}
                    .card()

                SectionHeader(title: "Colour roles")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: Space.xs) {
                    swatch("bg", Palette.bg); swatch("surface", Palette.surface)
                    swatch("surface2", Palette.surface2); swatch("border", Palette.border)
                    swatch("accent", Palette.accent); swatch("accentSubtle", Palette.accentSubtle)
                    swatch("success", Palette.success); swatch("danger", Palette.danger)
                    swatch("warning", Palette.warning); swatch("info", Palette.info)
                    swatch("record", Palette.record); swatch("textMuted", Palette.textMuted)
                    swatch("streak", Palette.streak); swatch("gold", Palette.gold)
                    swatch("unranked", Palette.unranked); swatch("chartFill", Palette.chartFill)
                    ForEach(Array(Palette.superset.enumerated()), id: \.offset) { i, c in
                        swatch("superset\(i + 1)", c)
                    }
                }
            }
            .padding(Layout.screenMargin)
        }
        .screenBackground()
        .navigationTitle("Design gallery")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func swatch(_ name: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                .fill(color)
                .frame(height: Layout.controlMd)
                .overlay(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).strokeBorder(Palette.border))
            Text(name).font(TypeScale.xs).foregroundStyle(Palette.textMuted).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}
