import SwiftUI

/// S15: shown right after saving a workout: XP earned, level-ups, rank-ups, records, muscles.
struct WorkoutSummaryView: View {
    let workoutId: String
    @Environment(WorkoutSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var summary: WorkoutSummary?
    @State private var reward: WorkoutReward?
    @State private var celebrate = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let summary {
                    VStack(alignment: .leading, spacing: Layout.cardGap) {
                        VStack(spacing: Space.xs) {
                            Image(systemName: headlineSymbol(summary))
                                .font(.system(size: Layout.emptyIcon * 1.4))
                                .foregroundStyle(summary.records.isEmpty && (reward?.rankUps.isEmpty ?? true) ? Palette.accent : Palette.record)
                                .scaleEffect(celebrate ? 1 : 0.4)
                                .animation(.spring(response: 0.45, dampingFraction: 0.55), value: celebrate)
                                .accessibilityHidden(true)
                            Text(summary.ordinal == 1 ? String(localized: "Your first workout is in") : String(localized: "Workout number \(summary.ordinal)"))
                                .font(TypeScale.xl)
                                .foregroundStyle(Palette.text)
                                .multilineTextAlignment(.center)
                            Text(summary.title)
                                .font(TypeScale.base)
                                .foregroundStyle(Palette.textMuted)
                            if let reward, reward.streakDays > 0 {
                                Label(String(localized: "\(reward.streakDays) days streak"), systemImage: "flame.fill")
                                    .font(TypeScale.label)
                                    .foregroundStyle(RankColors.streak)
                                    .padding(.top, Space.xxs)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.md)

                        if let reward {
                            rewardCard(reward)
                            if !reward.rankUps.isEmpty {
                                rankUpsCard(reward)
                            }
                        }

                        HStack(spacing: Space.sm) {
                            StatTile(value: Format.workoutLength(summary.durationSeconds), label: "Duration", boxed: true)
                            StatTile(value: Format.volume(summary.volumeKg, unit: session.settings.weightUnit), label: "Volume", boxed: true)
                            StatTile(value: "\(summary.setCount)", label: "Sets", boxed: true)
                        }

                        if !summary.records.isEmpty {
                            VStack(alignment: .leading, spacing: Space.sm) {
                                SectionHeader(title: "New records")
                                ForEach(Array(summary.records.enumerated()), id: \.offset) { _, r in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.exercise).font(TypeScale.base).foregroundStyle(Palette.text)
                                            Text(r.kind == .repMax ? String(localized: "Best \(r.reps)-rep weight") : r.kind.title)
                                                .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                                        }
                                        Spacer()
                                        Text(format(r)).font(TypeScale.numeric).foregroundStyle(Palette.record)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                            .card()
                        }

                        if !summary.muscles.isEmpty {
                            VStack(alignment: .leading, spacing: Space.sm) {
                                SectionHeader(title: "Muscles worked")
                                MuscleHeatmap(values: Dictionary(uniqueKeysWithValues: summary.muscles.map { ($0.muscle, $0.sets) }))
                                    .frame(height: 240)
                                let top = summary.muscles.first?.sets ?? 1
                                ForEach(summary.muscles.prefix(6), id: \.muscle) { m in
                                    HStack {
                                        Text(m.muscle.displayName).font(TypeScale.sm).foregroundStyle(Palette.text)
                                            .frame(width: 100, alignment: .leading)
                                        GeometryReader { geo in
                                            RoundedRectangle(cornerRadius: Radius.sm)
                                                .fill(Palette.accent)
                                                .frame(width: max(4, geo.size.width * m.sets / top))
                                        }
                                        .frame(height: 10)
                                        Text(Format.number(m.sets, maxDecimals: 1)).font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                                            .frame(width: 32, alignment: .trailing)
                                    }
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("\(m.muscle.displayName), \(Format.number(m.sets, maxDecimals: 1)) sets")
                                }
                                Text("Sets per muscle; secondary muscles count half.")
                                    .font(TypeScale.xs).foregroundStyle(Palette.textMuted)
                            }
                            .card()
                        }
                    }
                    .padding(Layout.screenMargin)
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() }
            }
            .onAppear {
                summary = try? session.db.workoutSummary(id: workoutId)
                reward = try? session.db.workoutReward(id: workoutId, calendar: session.settings.calendar)
                celebrate = true
                if let reward, reward.leveledUp || !reward.rankUps.isEmpty { Haptics.record() }
            }
        }
    }

    private func headlineSymbol(_ summary: WorkoutSummary) -> String {
        if let reward, !reward.rankUps.isEmpty { return "star.circle.fill" }
        return summary.records.isEmpty ? "checkmark.seal.fill" : "trophy.fill"
    }

    /// XP earned with its breakdown, and the level bar (level-up called out).
    private func rewardCard(_ r: WorkoutReward) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("+\(r.xp.total) XP")
                    .font(TypeScale.display)
                    .foregroundStyle(RankColors.accent)
                Spacer()
                if r.leveledUp {
                    Label(String(localized: "Level \(r.levelAfter.level)!"), systemImage: "arrow.up.circle.fill")
                        .font(TypeScale.label)
                        .foregroundStyle(Palette.record)
                }
            }
            XPBar(fraction: celebrate ? r.levelAfter.fraction : (r.leveledUp ? 0 : r.levelBefore.fraction))
                .frame(height: 8)
                .animation(.easeOut(duration: 0.9), value: celebrate)
            Text("Level \(r.levelAfter.level) · \(r.levelAfter.xpIntoLevel) / \(r.levelAfter.xpForNext) XP")
                .font(TypeScale.xs)
                .foregroundStyle(Palette.textMuted)
            VStack(alignment: .leading, spacing: 2) {
                xpLine(String(localized: "Workout finished"), XPRules.perWorkout)
                xpLine(String(localized: "\(r.xp.workingSets) working sets"), r.xp.workingSets * XPRules.perWorkingSet)
                if r.xp.records > 0 { xpLine(String(localized: "\(r.xp.records) records"), r.xp.records * XPRules.perRecord) }
                if r.xp.rankUps > 0 { xpLine(String(localized: "\(r.xp.rankUps) rank-ups"), r.xp.rankUps * XPRules.perRankUp) }
            }
        }
        .card()
    }

    private func xpLine(_ label: String, _ xp: Int) -> some View {
        HStack {
            Text(label).font(TypeScale.sm).foregroundStyle(Palette.text)
            Spacer()
            Text("+\(xp)").font(TypeScale.numeric).foregroundStyle(Palette.textMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private func rankUpsCard(_ r: WorkoutReward) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            SectionHeader(title: "Rank ups")
            ForEach(r.rankUps) { line in
                HStack(spacing: Space.sm) {
                    RankBadge(rank: line.from, size: 26)
                    Image(systemName: "arrow.right").foregroundStyle(Palette.textMuted)
                    RankBadge(rank: line.to, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.title).font(TypeScale.base).foregroundStyle(Palette.text)
                        Text("\(line.from.title) → \(line.to.title)")
                            .font(TypeScale.xs.weight(.semibold))
                            .foregroundStyle(line.to.tier.mainColor)
                    }
                    Spacer()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }

    private func format(_ r: WorkoutSummary.RecordLine) -> String {
        let s = session.settings
        switch r.kind {
        case .best1RM, .heaviestWeight, .repMax: return Format.weight(r.value, unit: s.weightUnit)
        case .bestSetVolume, .bestSessionVolume: return Format.volume(r.value, unit: s.weightUnit)
        case .mostReps, .mostSessionReps: return "\(Int(r.value)) reps"
        case .longestDuration: return Format.duration(Int(r.value))
        case .longestDistance: return "\(Format.number(s.distanceUnit.fromMetres(r.value))) \(s.distanceUnit.label)"
        }
    }
}
