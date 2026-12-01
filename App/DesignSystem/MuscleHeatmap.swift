import SwiftUI

/// Front and back body made of simple shapes (original artwork), each muscle filled by intensity.
struct MuscleHeatmap: View {
    /// Any scale; normalised to the largest value.
    let values: [Muscle: Double]
    var tint: Color = Palette.accent
    /// One figure only (the side with more of the values), no labels or legend: for thumbnails.
    var compact: Bool = false

    private struct Region: Identifiable {
        let id = UUID()
        let muscle: Muscle?
        let rect: CGRect
        var round = true
    }

    private static func r(_ m: Muscle?, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, round: Bool = true) -> Region {
        Region(muscle: m, rect: CGRect(x: x, y: y, width: w, height: h), round: round)
    }

    /// Shared outline pieces (head, hands, feet) in a 120 × 250 box.
    private static let outline: [Region] = [
        r(nil, 49, 4, 22, 24, round: false), r(nil, 15, 120, 12, 14), r(nil, 93, 120, 12, 14),
        r(nil, 42, 238, 14, 8), r(nil, 64, 238, 14, 8),
    ]

    private static let front: [Region] = outline + [
        r(.neck, 52, 28, 16, 10), r(.shoulders, 27, 40, 21, 21, round: false), r(.shoulders, 72, 40, 21, 21, round: false),
        r(.chest, 42, 44, 18, 24), r(.chest, 60, 44, 18, 24), r(.biceps, 22, 61, 12, 27), r(.biceps, 86, 61, 12, 27),
        r(.forearms, 18, 89, 11, 30), r(.forearms, 91, 89, 11, 30), r(.abdominals, 48, 70, 24, 44),
        r(.abductors, 35, 112, 8, 18), r(.abductors, 77, 112, 8, 18),
        r(.quadriceps, 40, 122, 17, 60), r(.quadriceps, 63, 122, 17, 60),
        r(.adductors, 55, 124, 5, 30), r(.adductors, 60, 124, 5, 30),
        r(.calves, 43, 188, 13, 48), r(.calves, 64, 188, 13, 48),
    ]

    private static let back: [Region] = outline + [
        r(.neck, 52, 28, 16, 8), r(.traps, 43, 34, 34, 18), r(.shoulders, 27, 40, 19, 19, round: false),
        r(.shoulders, 74, 40, 19, 19, round: false), r(.upperBack, 45, 53, 30, 20), r(.lats, 37, 60, 13, 36),
        r(.lats, 70, 60, 13, 36), r(.triceps, 22, 61, 12, 27), r(.triceps, 86, 61, 12, 27),
        r(.forearms, 18, 89, 11, 30), r(.forearms, 91, 89, 11, 30), r(.lowerBack, 48, 94, 24, 18),
        r(.glutes, 41, 113, 19, 23), r(.glutes, 60, 113, 19, 23),
        r(.hamstrings, 40, 138, 17, 48), r(.hamstrings, 63, 138, 17, 48),
        r(.calves, 43, 188, 13, 48), r(.calves, 64, 188, 13, 48),
    ]

    var body: some View {
        Group {
            if compact {
                shape(showsBack ? Self.back : Self.front)
            } else {
                VStack(spacing: Space.xs) {
                    HStack(spacing: Space.lg) {
                        figure(Self.front, label: "Front")
                        figure(Self.back, label: "Back")
                    }
                    legend
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private static let backMuscles: Set<Muscle> = [.traps, .upperBack, .lats, .triceps, .lowerBack, .glutes, .hamstrings]

    private var showsBack: Bool {
        let back = values.filter { Self.backMuscles.contains($0.key) }.values.reduce(0, +)
        let front = values.filter { !Self.backMuscles.contains($0.key) }.values.reduce(0, +)
        return back > front
    }

    private var maxValue: Double { max(values.values.max() ?? 0, 0.0001) }

    private func fill(_ m: Muscle?) -> Color {
        guard let m else { return Palette.surface2 }
        let v = (values[m] ?? 0) / maxValue
        return v <= 0.001 ? Palette.surface2 : tint.opacity(0.25 + 0.75 * min(1, v))
    }

    private func figure(_ regions: [Region], label: LocalizedStringKey) -> some View {
        VStack(spacing: Space.xxs) {
            shape(regions)
            Text(label).font(TypeScale.xs).foregroundStyle(Palette.textMuted)
        }
        .frame(maxWidth: 140)
    }

    private func shape(_ regions: [Region]) -> some View {
        GeometryReader { geo in
            let s = min(geo.size.width / 120, geo.size.height / 250)
            let dx = (geo.size.width - 120 * s) / 2
            ZStack(alignment: .topLeading) {
                ForEach(regions) { region in
                    let rect = region.rect
                    Group {
                        if region.round {
                            RoundedRectangle(cornerRadius: min(rect.width, rect.height) * s * 0.45, style: .continuous)
                                .fill(fill(region.muscle))
                        } else {
                            Ellipse().fill(fill(region.muscle))
                        }
                    }
                    .frame(width: rect.width * s, height: rect.height * s)
                    .position(x: dx + rect.midX * s, y: rect.midY * s)
                }
            }
        }
        .aspectRatio(120 / 250, contentMode: .fit)
    }

    private var legend: some View {
        HStack(spacing: Space.xs) {
            Text("Less").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
            ForEach([0.25, 0.5, 0.75, 1.0], id: \.self) { o in
                RoundedRectangle(cornerRadius: 3).fill(tint.opacity(o)).frame(width: 18, height: 8)
            }
            Text("More").font(TypeScale.xs).foregroundStyle(Palette.textMuted)
        }
    }

    private var accessibilitySummary: String {
        let top = values.sorted { $0.value > $1.value }.prefix(3).map(\.key.displayName)
        return top.isEmpty ? String(localized: "No muscles trained") : String(localized: "Most worked: \(top.joined(separator: ", "))")
    }
}
