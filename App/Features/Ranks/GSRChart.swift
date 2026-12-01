import SwiftUI
import Charts

/// Global strength rating after each ranked workout, with the tier divisions on the y axis.
struct GSRChart: View {
    let points: [RankHistory.Point]

    enum Period: CaseIterable, Hashable {
        case month, threeMonths, sixMonths, year, all

        var label: String {
            switch self {
            case .month: return String(localized: "1M")
            case .threeMonths: return String(localized: "3M")
            case .sixMonths: return String(localized: "6M")
            case .year: return String(localized: "1Y")
            case .all: return String(localized: "All")
            }
        }

        var start: Date? {
            let c = Calendar.current
            switch self {
            case .month: return c.date(byAdding: .month, value: -1, to: Date())
            case .threeMonths: return c.date(byAdding: .month, value: -3, to: Date())
            case .sixMonths: return c.date(byAdding: .month, value: -6, to: Date())
            case .year: return c.date(byAdding: .year, value: -1, to: Date())
            case .all: return nil
            }
        }
    }

    @State private var period: Period = .month

    private var visible: [RankHistory.Point] {
        guard let start = period.start else { return points }
        return points.filter { $0.date >= start }
    }

    private var domain: ClosedRange<Double> {
        let values = visible.map(\.gsr)
        let lo = max(0, (values.min() ?? 0) - 40)
        let hi = (values.max() ?? 100) + 40
        return lo...max(hi, lo + 80)
    }

    /// Division boundaries inside the visible range.
    private var ticks: [Double] {
        var all: [Double] = [1, 67, 134]
        for tier in 2...9 {
            let base = Double(tier) * 100
            all += tier == 9 ? [base] : [base, base + 33.333, base + 66.667]
        }
        let inRange = all.filter { domain.contains($0) }
        return inRange.count > 6 ? stride(from: 0, to: inRange.count, by: 2).map { inRange[$0] } : inRange
    }

    private static func short(_ score: Double) -> String {
        guard let rank = StrengthEngine.rank(score: score + 0.01) else { return "" }
        let initial = String(rank.tier.name.prefix(1))
        return initial + (rank.division.map { String($0.rawValue) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text("GSR over time")
                    .font(TypeScale.lg)
                    .foregroundStyle(.white)
                Spacer()
                Menu {
                    ForEach(Period.allCases, id: \.self) { p in
                        Button(p.label) { period = p }
                    }
                } label: {
                    Label(period.label, systemImage: "chevron.down")
                        .font(TypeScale.sm.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, Space.sm)
                        .frame(minHeight: Layout.controlSm)
                        .background(RankColors.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                }
                .accessibilityLabel("Period: \(period.label)")
            }
            if visible.isEmpty {
                Text("No ranked workout in this period.")
                    .font(TypeScale.sm)
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(visible) { p in
                    AreaMark(x: .value("Date", p.date), yStart: .value("Base", domain.lowerBound), yEnd: .value("GSR", p.gsr))
                        .foregroundStyle(LinearGradient(colors: [RankColors.accent.opacity(0.45), RankColors.accent.opacity(0.05)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", p.date), y: .value("GSR", p.gsr))
                        .foregroundStyle(RankColors.accent)
                    PointMark(x: .value("Date", p.date), y: .value("GSR", p.gsr))
                        .foregroundStyle(RankColors.accent)
                        .symbolSize(28)
                }
                .chartYScale(domain: domain)
                .chartYAxis {
                    AxisMarks(position: .leading, values: ticks) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                            .foregroundStyle(RankColors.border)
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(Self.short(v))
                                    .font(TypeScale.xs.weight(.bold))
                                    .foregroundStyle(StrengthEngine.rank(score: v + 0.01)?.tier.mainColor ?? .white)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel().foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(height: 200)
                .accessibilityLabel("Global strength rating over time")
            }
        }
        .padding(Space.md)
        .background(RankColors.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).stroke(RankColors.border, lineWidth: 1))
    }
}
