import SwiftUI

/// The 52 pt status header above every tab: avatar with level and XP bar (opens Profile), your
/// global rank, the daily streak and the rank calculator.
struct StatusHeader: View {
    @Environment(WorkoutSession.self) private var session
    let onAvatar: () -> Void
    let onCalculator: () -> Void

    @State private var rank: Rank?
    @State private var progress: PlayerProgress = .empty

    var body: some View {
        HStack(spacing: Space.sm) {
            Button(action: onAvatar) {
                HStack(spacing: Space.xs) {
                    Image(systemName: "person.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(RankColors.surfaceRaised, in: Circle())
                        .overlay(Circle().stroke(RankColors.accent, lineWidth: 2))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Lv.\(progress.level.level)")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        XPBar(fraction: progress.level.fraction)
                            .frame(width: 64, height: 6)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile")
            .accessibilityValue(String(localized: "Level \(progress.level.level), \(progress.level.xpIntoLevel) of \(progress.level.xpForNext) XP"))

            HStack(spacing: Space.xs) {
                RankBadge(rank: rank, size: 22)
                Text(rank?.label ?? String(localized: "Unranked"))
                    .font(TypeScale.xs.weight(.bold))
                    .foregroundStyle(rank?.tier.mainColor ?? .white.opacity(0.6))
            }
            .accessibilityElement(children: .combine)

            Spacer()

            HStack(spacing: 3) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(progress.streakDays > 0 ? RankColors.streak : .white.opacity(0.35))
                Text("\(progress.streakDays)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Streak: \(progress.streakDays) days"))

            Button(action: onCalculator) {
                Image(systemName: "plus.forwardslash.minus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: Layout.tapTargetMin, height: Layout.tapTargetMin)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rank calculator")
        }
        .padding(.horizontal, Layout.screenMargin)
        .frame(height: 52)
        .background(RankColors.background.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) {
            Rectangle().fill(RankColors.border).frame(height: 1)
        }
        .task(id: session.historyVersion) {
            rank = (try? session.db.rankOverview())?.gsrRank
            progress = (try? session.db.playerProgress(calendar: session.settings.calendar)) ?? .empty
        }
    }
}

/// Thin XP bar: dark track, blue fill.
struct XPBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(RankColors.surfaceRaised)
                Capsule().fill(RankColors.accent)
                    .frame(width: max(geo.size.height, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Bottom bar: Home, Ranks, the raised hexagonal + button, History, Profile.
struct MainTabBar: View {
    @Binding var tab: AppTab
    let workoutRunning: Bool
    /// Called with the tab tapped (RootView switches, or pops back to the first screen).
    let onSelect: (AppTab) -> Void
    let onPlus: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Home", "house.fill")
            item(.ranks, "Ranks", "star.square.fill")
            Color.clear.frame(width: 72, height: 1)
            item(.history, "History", "clock.arrow.circlepath")
            item(.profile, "Profile", "person.crop.circle")
        }
        .padding(.top, Space.xs)
        .padding(.bottom, Space.xxs)
        .background(RankColors.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(RankColors.border).frame(height: 1)
        }
        .overlay(alignment: .top) {
            Button(action: onPlus) {
                Image(systemName: workoutRunning ? "play.fill" : "plus")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(Palette.onAccent)
                    .frame(width: 48, height: 48)
                    .background(RoundedHexagon().fill(RankColors.accent))
                    .shadow(color: RankColors.accent.opacity(0.45), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .offset(y: -18)
            .accessibilityLabel(workoutRunning ? "Back to the workout" : "Start a workout")
        }
    }

    private func item(_ value: AppTab, _ title: LocalizedStringKey, _ symbol: String) -> some View {
        let selected = tab == value
        return Button { onSelect(value) } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.5))
            .frame(maxWidth: .infinity, minHeight: Layout.tapTargetMin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
