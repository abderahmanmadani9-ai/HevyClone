import SwiftUI

/// Ranks tab: Your Rank (global rank and every ranked exercise), Bodygraph (muscle ranks) and
/// the Calculator. Scores come from StrengthEngine (male standards, your body weight per workout).
struct RanksView: View {
    @Environment(WorkoutSession.self) private var session

    enum Pane: Hashable, CaseIterable {
        case yourRank, bodygraph, calculator

        var title: LocalizedStringKey {
            switch self {
            case .yourRank: return "Your Rank"
            case .bodygraph: return "Bodygraph"
            case .calculator: return "Calculator"
            }
        }
    }

    @State private var pane: Pane = .yourRank
    @State private var overview: RankOverview = .empty

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(Pane.allCases, id: \.self) { p in
                        RankPill(title: p.title, isSelected: p == pane) { pane = p }
                    }
                }
                .padding(.horizontal, Layout.screenMargin)
                .padding(.vertical, Space.xs)
            }
            switch pane {
            case .yourRank:
                ScrollView { YourRankPane(overview: overview).padding(Layout.screenMargin) }
            case .bodygraph:
                ScrollView { MuscleRanksPane(overview: overview).padding(Layout.screenMargin) }
            case .calculator:
                RankCalculatorView()
            }
        }
        .background(RankColors.background.ignoresSafeArea())
        .navigationTitle("Ranks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(RankColors.background, for: .navigationBar)
        .activeWorkoutBar()
        .task(id: session.historyVersion) {
            overview = (try? session.db.rankOverview()) ?? .empty
        }
    }
}

/// Pill-shaped sub-tab.
struct RankPill: View {
    let title: LocalizedStringKey
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(TypeScale.sm.weight(.semibold))
                .foregroundStyle(isSelected ? Color(hex: 0x06121F) : Color.white)
                .padding(.horizontal, Space.md)
                .frame(minHeight: Layout.controlSm + 4)
                .background(isSelected ? RankColors.accent : RankColors.surfaceRaised, in: Capsule())
                .overlay(Capsule().stroke(isSelected ? Color.clear : RankColors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Your Rank

struct YourRankPane: View {
    @Environment(WorkoutSession.self) private var session
    let overview: RankOverview

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardGap) {
            RankBanner(rank: overview.gsrRank, score: overview.gsr)
            if let bw = overview.currentBodyweightKg {
                Text("Latest body weight: \(Format.weight(bw, unit: session.settings.weightUnit)). Each set is scored with the body weight of its workout.")
                    .font(TypeScale.xs)
                    .foregroundStyle(Color.white.opacity(0.6))
            }
            Text("Exercise ranks")
                .font(TypeScale.lg)
                .foregroundStyle(Color.white)
                .padding(.top, Space.xs)
            if overview.exercises.isEmpty {
                Text("Log a working set of a ranked exercise and save the workout with your body weight to get your first rank.")
                    .font(TypeScale.sm)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(Space.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RankColors.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            }
            ForEach(overview.exercises) { e in
                NavigationLink {
                    ExerciseDetailView(templateId: e.templateId)
                } label: {
                    ExerciseRankRow(summary: e)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// The big banner: global rank in the tier's colours.
struct RankBanner: View {
    let rank: Rank?
    let score: Double?

    var body: some View {
        VStack(spacing: Space.sm) {
            RankBadge(rank: rank, size: 84)
            Text(rank?.label.uppercased() ?? String(localized: "UNRANKED"))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            if let score {
                Text("Global strength rating \(Int(score.rounded()))")
                    .font(TypeScale.xs)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.xl)
        .background {
            if let rank {
                rank.tier.gradient
            } else {
                RankColors.surface
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
            .stroke(rank?.tier.borderColor ?? RankColors.border, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }
}

struct ExerciseRankRow: View {
    @Environment(WorkoutSession.self) private var session
    let summary: ExerciseRankSummary

    var body: some View {
        HStack(spacing: Space.sm) {
            if let template = try? session.db.exercise(id: summary.templateId) {
                ExerciseMediaFrame(template: template, size: 44, cornerRadius: 10)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.title)
                    .font(TypeScale.base.weight(.semibold))
                    .foregroundStyle(.white)
                Text("1RM \(Format.weight(summary.bestE1RM, unit: session.settings.weightUnit)) · score \(Int(summary.bestScore.rounded()))")
                    .font(TypeScale.xs)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                RankBadge(rank: summary.rank, size: 28)
                Text(summary.rank?.label ?? "")
                    .font(TypeScale.xs.weight(.semibold))
                    .foregroundStyle(summary.rank?.tier.mainColor ?? .white)
            }
        }
        .padding(Space.sm)
        .background(RankColors.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).stroke(RankColors.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Muscles

/// Ranks of the 16 muscles. The front/back body graph drawn per muscle comes with the next phase;
/// this pane shows the same scores as a list over the provisional heat map.
struct MuscleRanksPane: View {
    let overview: RankOverview

    private var heat: [Muscle: Double] {
        var out: [Muscle: Double] = [:]
        for (m, s) in overview.muscleScores { out[m.legacy] = max(out[m.legacy] ?? 0, s) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardGap) {
            Text("Ranked Bodygraph")
                .font(TypeScale.lg)
                .foregroundStyle(.white)
            MuscleHeatmap(values: heat, tint: RankColors.accent)
                .frame(maxHeight: 260)
                .padding(Space.md)
                .frame(maxWidth: .infinity)
                .background(RankColors.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            Text("Muscle rankings")
                .font(TypeScale.lg)
                .foregroundStyle(.white)
            ForEach(RankMuscle.allCases) { m in
                let score = overview.muscleScores[m]
                let rank = score.flatMap { StrengthEngine.rank(score: $0) }
                HStack(spacing: Space.sm) {
                    RankBadge(rank: rank, size: 28)
                    Text(m.displayName)
                        .font(TypeScale.base.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(rank?.label ?? String(localized: "Unranked"))
                        .font(TypeScale.sm.weight(.semibold))
                        .foregroundStyle(rank?.tier.mainColor ?? .white.opacity(0.5))
                }
                .padding(Space.sm)
                .background(rank == nil ? RankColors.unranked : RankColors.surface,
                            in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }
}
