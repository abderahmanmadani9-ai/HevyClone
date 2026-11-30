import SwiftUI

/// The one button style of the app. Variants and sizes come from components.md.
struct AppButtonStyle: ButtonStyle {
    enum Variant { case primary, secondary, tinted, ghost, destructive, destructiveGhost }
    enum Size { case sm, md, lg }

    var variant: Variant = .primary
    var size: Size = .md
    var fullWidth: Bool = false

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(size == .sm ? TypeScale.sm.weight(.semibold) : TypeScale.label)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, size == .sm ? Space.sm : Space.md)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background(background, in: RoundedRectangle(cornerRadius: size == .lg ? Radius.lg : Radius.md, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: configuration.isPressed)
    }

    private var height: CGFloat {
        switch size {
        case .sm: return Layout.controlSm
        case .md: return Layout.controlMd
        case .lg: return Layout.controlLg
        }
    }

    private var foreground: Color {
        switch variant {
        case .primary: return Palette.onAccent
        case .secondary: return Palette.text
        case .tinted: return Palette.accentText
        case .ghost: return Palette.accentText
        case .destructive: return Palette.onDanger
        case .destructiveGhost: return Palette.danger
        }
    }

    private var background: Color {
        switch variant {
        case .primary: return Palette.accent
        case .secondary: return Palette.surface2
        case .tinted: return Palette.accentSubtle
        case .ghost, .destructiveGhost: return .clear
        case .destructive: return Palette.danger
        }
    }
}

extension ButtonStyle where Self == AppButtonStyle {
    static func app(_ variant: AppButtonStyle.Variant = .primary,
                    size: AppButtonStyle.Size = .md,
                    fullWidth: Bool = false) -> AppButtonStyle {
        AppButtonStyle(variant: variant, size: size, fullWidth: fullWidth)
    }
}
