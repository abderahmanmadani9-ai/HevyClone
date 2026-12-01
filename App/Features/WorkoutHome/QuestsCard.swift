import SwiftUI

/// Home: daily streak, level and today's / this week's solo quests.
struct QuestsCard: View {
    let progress: PlayerProgress

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(progress.streakDays)", systemImage: "flame.fill")
                        .font(TypeScale.xl)
                        .foregroundStyle(progress.streakDays > 0 ? RankColors.streak : Palette.textMuted)
                    Text(progress.streakDays == 1 ? LocalizedStringKey("day streak") : LocalizedStringKey("days streak"))
                        .font(TypeScale.xs)
                        .foregroundStyle(Palette.textMuted)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Level \(progress.level.level)")
                        .font(TypeScale.label)
                        .foregroundStyle(Palette.text)
                    XPBar(fraction: progress.level.fraction)
                        .frame(width: 120, height: 6)
                    Text("\(progress.level.xpIntoLevel) / \(progress.level.xpForNext) XP")
                        .font(TypeScale.xs)
                        .foregroundStyle(Palette.textMuted)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Streak: a workout a day counts once; up to 3 days off keep it going.")
                .font(TypeScale.xs)
                .foregroundStyle(Palette.textMuted)
            Divider()
            questList(title: "Today", quests: progress.dailyQuests)
            questList(title: "This week", quests: progress.weeklyQuests)
        }
        .card()
    }

    private func questList(title: LocalizedStringKey, quests: [Quest]) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title).font(TypeScale.sm.weight(.semibold)).foregroundStyle(Palette.textMuted)
            ForEach(quests) { q in
                HStack(spacing: Space.sm) {
                    Image(systemName: q.isDone ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(q.isDone ? Palette.success : Palette.textMuted)
                    Text(q.title)
                        .font(TypeScale.base)
                        .foregroundStyle(Palette.text)
                        .strikethrough(q.isDone, color: Palette.textMuted)
                    Spacer()
                    Text("\(min(q.progress, q.goal))/\(q.goal)")
                        .font(TypeScale.numeric)
                        .foregroundStyle(q.isDone ? Palette.success : Palette.textMuted)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
