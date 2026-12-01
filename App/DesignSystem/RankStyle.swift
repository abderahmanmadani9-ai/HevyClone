import SwiftUI

// Colours and pieces of the ranked screens. Rank tier colours come from RankTier.palette.

extension Color {
    /// 0xRRGGBB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Names the ranked screens use, mapped onto the palette roles (tokens.json). Only the light card
/// behind exercise pictures is fixed.
enum RankColors {
    static let background = Palette.bg
    static let surface = Palette.surface
    static let surfaceRaised = Palette.surface2
    static let border = Palette.border
    static let accent = Palette.accent
    static let streak = Palette.streak
    static let unranked = Palette.unranked
    static let mediaLight = Color(hex: 0xF1F5F9)
    static let mediaDark = LinearGradient(colors: [surfaceRaised, surface], startPoint: .top, endPoint: .bottom)
}

extension RankTier {
    var mainColor: Color { Color(hex: palette.main) }
    var borderColor: Color { Color(hex: palette.border) }
    var gradient: LinearGradient {
        LinearGradient(colors: palette.gradient.map { Color(hex: $0) }, startPoint: .leading, endPoint: .trailing)
    }
}

/// Six-sided badge in the tier's colours, with the division numeral (original artwork).
struct RankBadge: View {
    let rank: Rank?
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Hexagon()
                .fill(rank.map { AnyShapeStyle($0.tier.gradient) } ?? AnyShapeStyle(RankColors.unranked))
            Hexagon()
                .stroke(rank?.tier.borderColor ?? RankColors.border, lineWidth: max(1.5, size * 0.05))
            Hexagon()
                .inset(by: size * 0.2)
                .stroke(Color.white.opacity(0.35), lineWidth: max(1, size * 0.03))
            Text(rank?.division?.roman ?? (rank == nil ? "–" : "★"))
                .font(.system(size: size * 0.3, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
        }
        .frame(width: size, height: size * 1.1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rank?.title ?? String(localized: "Unranked"))
    }
}

/// Pointy-top hexagon filling its frame.
struct Hexagon: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let h = r.height
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + h * 0.25))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + h * 0.75))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + h * 0.75))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + h * 0.25))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> Hexagon {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Rounded hexagon for the central + button.
struct RoundedHexagon: Shape {
    var cornerRadius: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let points: [CGPoint] = (0..<6).map { i in
            let angle = Double(i) * .pi / 3 - .pi / 2
            return CGPoint(x: rect.midX + rect.width / 2 * cos(angle), y: rect.midY + rect.height / 2 * sin(angle))
        }
        var p = Path()
        for i in 0..<6 {
            let prev = points[(i + 5) % 6], cur = points[i], next = points[(i + 1) % 6]
            let a = CGPoint(x: cur.x + (prev.x - cur.x) * 0.2, y: cur.y + (prev.y - cur.y) * 0.2)
            let b = CGPoint(x: cur.x + (next.x - cur.x) * 0.2, y: cur.y + (next.y - cur.y) * 0.2)
            if i == 0 { p.move(to: a) } else { p.addLine(to: a) }
            p.addQuadCurve(to: b, control: cur)
        }
        p.closeSubpath()
        return p
    }
}
