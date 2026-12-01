import SwiftUI

/// Front and back silhouettes (original artwork) with the 16 ranked muscles filled in their
/// rank's colour; unranked muscles stay dark. Tap a muscle to select it.
struct RankedBodygraph: View {
    let muscleScores: [RankMuscle: Double]
    @Binding var selected: RankMuscle?

    private struct Zone: Identifiable {
        let id = UUID()
        let muscle: RankMuscle
        let rect: CGRect
        var ellipse = false
    }

    private static func z(_ m: RankMuscle, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, ellipse: Bool = false) -> Zone {
        Zone(muscle: m, rect: CGRect(x: x, y: y, width: w, height: h), ellipse: ellipse)
    }

    /// Body pieces in a 120 × 250 box: head, neck, torso, arms, hands, legs, feet.
    private static let silhouette: [(CGRect, Bool)] = [
        (CGRect(x: 49, y: 2, width: 22, height: 26), true),
        (CGRect(x: 53, y: 24, width: 14, height: 12), false),
        (CGRect(x: 34, y: 34, width: 52, height: 84), false),
        (CGRect(x: 18, y: 38, width: 18, height: 54), false),
        (CGRect(x: 84, y: 38, width: 18, height: 54), false),
        (CGRect(x: 15, y: 88, width: 15, height: 34), false),
        (CGRect(x: 90, y: 88, width: 15, height: 34), false),
        (CGRect(x: 14, y: 120, width: 12, height: 14), true),
        (CGRect(x: 94, y: 120, width: 12, height: 14), true),
        (CGRect(x: 38, y: 112, width: 21, height: 128), false),
        (CGRect(x: 61, y: 112, width: 21, height: 128), false),
        (CGRect(x: 40, y: 236, width: 16, height: 10), true),
        (CGRect(x: 64, y: 236, width: 16, height: 10), true),
    ]

    private static let front: [Zone] = [
        z(.traps, 45, 31, 10, 8, ellipse: true), z(.traps, 65, 31, 10, 8, ellipse: true),
        z(.sideDelts, 19, 39, 10, 20, ellipse: true), z(.sideDelts, 91, 39, 10, 20, ellipse: true),
        z(.frontDelts, 28, 37, 15, 19, ellipse: true), z(.frontDelts, 77, 37, 15, 19, ellipse: true),
        z(.chest, 41, 41, 19, 24), z(.chest, 60, 41, 19, 24),
        z(.biceps, 21, 59, 12, 27, ellipse: true), z(.biceps, 87, 59, 12, 27, ellipse: true),
        z(.forearms, 17, 89, 11, 30, ellipse: true), z(.forearms, 92, 89, 11, 30, ellipse: true),
        z(.abs, 48, 67, 24, 46),
        z(.quads, 39, 120, 19, 62, ellipse: true), z(.quads, 62, 120, 19, 62, ellipse: true),
        z(.calves, 42, 190, 13, 44, ellipse: true), z(.calves, 65, 190, 13, 44, ellipse: true),
    ]

    private static let back: [Zone] = [
        z(.traps, 42, 30, 36, 22, ellipse: true),
        z(.sideDelts, 19, 39, 10, 20, ellipse: true), z(.sideDelts, 91, 39, 10, 20, ellipse: true),
        z(.rearDelts, 28, 37, 15, 19, ellipse: true), z(.rearDelts, 77, 37, 15, 19, ellipse: true),
        z(.upperBack, 45, 50, 30, 20),
        z(.lats, 36, 58, 14, 38, ellipse: true), z(.lats, 70, 58, 14, 38, ellipse: true),
        z(.triceps, 21, 59, 12, 27, ellipse: true), z(.triceps, 87, 59, 12, 27, ellipse: true),
        z(.forearms, 17, 89, 11, 30, ellipse: true), z(.forearms, 92, 89, 11, 30, ellipse: true),
        z(.lowerBack, 48, 93, 24, 19),
        z(.glutes, 40, 112, 20, 25, ellipse: true), z(.glutes, 60, 112, 20, 25, ellipse: true),
        z(.hamstrings, 39, 139, 19, 48, ellipse: true), z(.hamstrings, 62, 139, 19, 48, ellipse: true),
        z(.calves, 42, 190, 13, 44, ellipse: true), z(.calves, 65, 190, 13, 44, ellipse: true),
    ]

    var body: some View {
        HStack(spacing: Space.xl) {
            figure(Self.front)
            figure(Self.back)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private func color(_ m: RankMuscle) -> Color {
        guard let score = muscleScores[m], let rank = StrengthEngine.rank(score: score) else { return RankColors.unranked }
        return rank.tier.mainColor
    }

    private func figure(_ zones: [Zone]) -> some View {
        GeometryReader { geo in
            let s = min(geo.size.width / 120, geo.size.height / 250)
            let dx = (geo.size.width - 120 * s) / 2
            ZStack(alignment: .topLeading) {
                ForEach(Array(Self.silhouette.enumerated()), id: \.offset) { _, piece in
                    let r = piece.0
                    Group {
                        if piece.1 {
                            Ellipse().fill(Color(hex: 0xD5DBE5))
                        } else {
                            RoundedRectangle(cornerRadius: min(r.width, r.height) * s * 0.45, style: .continuous)
                                .fill(Color(hex: 0xD5DBE5))
                        }
                    }
                    .frame(width: r.width * s, height: r.height * s)
                    .position(x: dx + r.midX * s, y: r.midY * s)
                }
                ForEach(zones) { zone in
                    let r = zone.rect
                    let isSelected = selected == zone.muscle
                    Group {
                        if zone.ellipse {
                            Ellipse().fill(color(zone.muscle))
                                .overlay(Ellipse().stroke(isSelected ? Color.white : Color.black.opacity(0.25), lineWidth: isSelected ? 2 : 0.8))
                        } else {
                            RoundedRectangle(cornerRadius: min(r.width, r.height) * s * 0.35, style: .continuous)
                                .fill(color(zone.muscle))
                                .overlay(RoundedRectangle(cornerRadius: min(r.width, r.height) * s * 0.35, style: .continuous)
                                    .stroke(isSelected ? Color.white : Color.black.opacity(0.25), lineWidth: isSelected ? 2 : 0.8))
                        }
                    }
                    .frame(width: r.width * s, height: r.height * s)
                    .position(x: dx + r.midX * s, y: r.midY * s)
                    .onTapGesture { selected = selected == zone.muscle ? nil : zone.muscle }
                }
            }
        }
        .aspectRatio(120 / 250, contentMode: .fit)
    }

    private var summary: String {
        let ranked = muscleScores.count
        return String(localized: "Body graph: \(ranked) of 16 muscles ranked")
    }
}

/// Muscle groups of the ranking list, as in the body graph.
enum MuscleGroup: String, CaseIterable, Identifiable {
    case chest, back, shoulders, arms, legs, core

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chest: return String(localized: "Chest")
        case .back: return String(localized: "Back")
        case .shoulders: return String(localized: "Shoulders")
        case .arms: return String(localized: "Arms")
        case .legs: return String(localized: "Legs")
        case .core: return String(localized: "Core")
        }
    }

    var symbol: String {
        switch self {
        case .chest: return "figure.strengthtraining.traditional"
        case .back: return "figure.rower"
        case .shoulders: return "figure.arms.open"
        case .arms: return "hand.raised.fill"
        case .legs: return "figure.walk"
        case .core: return "figure.core.training"
        }
    }

    var muscles: [RankMuscle] {
        switch self {
        case .chest: return [.chest]
        case .back: return [.lats, .upperBack, .traps]
        case .shoulders: return [.frontDelts, .sideDelts, .rearDelts]
        case .arms: return [.biceps, .triceps, .forearms]
        case .legs: return [.quads, .hamstrings, .glutes, .calves]
        case .core: return [.abs, .lowerBack]
        }
    }
}

/// Expandable groups: "Arms · 2/3 ranked", the group's rank from its ranked muscles, then each muscle.
struct MuscleGroupsList: View {
    let muscleScores: [RankMuscle: Double]
    @Binding var selected: RankMuscle?
    @State private var expanded: Set<MuscleGroup> = []

    var body: some View {
        VStack(spacing: Space.xs) {
            ForEach(MuscleGroup.allCases) { group in
                groupCard(group)
            }
        }
        .onChange(of: selected) { _, m in
            guard let m, let g = MuscleGroup.allCases.first(where: { $0.muscles.contains(m) }) else { return }
            expanded.insert(g)
        }
    }

    private func groupCard(_ group: MuscleGroup) -> some View {
        let scores = group.muscles.compactMap { muscleScores[$0] }
        let groupRank = scores.isEmpty ? nil : StrengthEngine.rank(score: scores.reduce(0, +) / Double(scores.count))
        let complete = scores.count == group.muscles.count
        let isOpen = expanded.contains(group)
        return VStack(spacing: 0) {
            Button {
                if isOpen { expanded.remove(group) } else { expanded.insert(group) }
            } label: {
                HStack(spacing: Space.sm) {
                    Image(systemName: group.symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x0B1324))
                        .frame(width: 40, height: 44)
                        .background(Hexagon().fill(Color(hex: 0xBFD6F2)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.title).font(TypeScale.label).foregroundStyle(.white)
                        if complete, let groupRank {
                            Text(groupRank.title.uppercased())
                                .font(TypeScale.xs.weight(.heavy))
                                .foregroundStyle(groupRank.tier.borderColor)
                        } else {
                            Text("\(scores.count)/\(group.muscles.count) ranked")
                                .font(TypeScale.xs)
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(Space.sm)
                .background {
                    if complete, let groupRank {
                        groupRank.tier.gradient.opacity(0.55)
                    } else {
                        RankColors.surfaceRaised
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides the muscles" : "Shows the muscles")

            if isOpen {
                ForEach(group.muscles) { m in
                    let rank = muscleScores[m].flatMap { StrengthEngine.rank(score: $0) }
                    HStack(spacing: Space.sm) {
                        RankBadge(rank: rank, size: 24)
                        Text(m.displayName).font(TypeScale.base).foregroundStyle(.white)
                        Spacer()
                        Text(rank?.label ?? String(localized: "Unranked"))
                            .font(TypeScale.sm.weight(.semibold))
                            .foregroundStyle(rank?.tier.mainColor ?? .white.opacity(0.5))
                    }
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, Space.xs)
                    .background(selected == m ? RankColors.accent.opacity(0.15) : Color.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { selected = m }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .background(RankColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).stroke(RankColors.border, lineWidth: 1))
    }
}
