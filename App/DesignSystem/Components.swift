import SwiftUI
import UIKit

// MARK: - Card

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }

    /// Screen background used by every root screen.
    func screenBackground() -> some View {
        background(Palette.bg.ignoresSafeArea())
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title.uppercased())
            .font(TypeScale.xs)
            .foregroundStyle(Palette.textMuted)
            .tracking(0.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Stat tile

struct StatTile: View {
    let value: String
    let label: String
    var boxed: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(value)
                .font(TypeScale.stat)
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(TypeScale.xs)
                .foregroundStyle(Palette.textMuted)
        }
        .frame(maxWidth: boxed ? .infinity : nil, alignment: .leading)
        .padding(boxed ? Space.md : 0)
        .background(boxed ? Palette.surface : Color.clear,
                    in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Set type chip

struct SetTypeChip: View {
    let type: SetType
    /// Working-set number shown for normal sets.
    let number: Int

    var body: some View {
        Text(label)
            .font(TypeScale.label)
            .foregroundStyle(color)
            .frame(width: Layout.setColSet, height: Layout.tapTargetMin)
            .contentShape(Rectangle())
            .accessibilityLabel(accessibility)
    }

    private var label: String {
        switch type {
        case .normal: return "\(number)"
        case .warmup: return "W"
        case .failure: return "F"
        case .dropset: return "D"
        }
    }

    private var color: Color {
        switch type {
        case .normal: return Palette.text
        case .warmup: return Palette.warning
        case .failure: return Palette.danger
        case .dropset: return Palette.info
        }
    }

    private var accessibility: String {
        switch type {
        case .normal: return "Set \(number)"
        case .warmup: return "Warm-up set"
        case .failure: return "Set to failure"
        case .dropset: return "Drop set"
        }
    }
}

// MARK: - Set checkbox

struct SetCheckbox: View {
    let isOn: Bool
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                .fill(isOn ? Palette.success : Color.clear)
            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                .strokeBorder(isOn ? Palette.success : Palette.borderInput, lineWidth: 2)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Palette.surface)
            }
        }
        .frame(width: Layout.checkSize, height: Layout.checkSize)
        .frame(width: Layout.setColCheck, height: Layout.tapTargetMin)
        .contentShape(Rectangle())
    }
}

// MARK: - Filter chip

struct FilterChip: View {
    let title: String
    var isSelected: Bool = false
    var showsClear: Bool = false

    var body: some View {
        HStack(spacing: Space.xxs) {
            Text(title)
            if showsClear && isSelected {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            } else if !isSelected {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
        }
        .font(TypeScale.sm.weight(.semibold))
        .foregroundStyle(isSelected ? Palette.accentText : Palette.text)
        .padding(.horizontal, Space.sm)
        .frame(height: Layout.chipHeight)
        .background(isSelected ? Palette.accentSubtle : Palette.surface2, in: Capsule())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Record badge

struct RecordBadge: View {
    let label: String
    var body: some View {
        Label(label, systemImage: "trophy.fill")
            .font(TypeScale.xs)
            .foregroundStyle(Palette.record)
            .padding(.horizontal, Space.xs)
            .padding(.vertical, 2)
            .background(Palette.recordSubtle, in: Capsule())
    }
}

// MARK: - Empty state

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Space.sm) {
            Image(systemName: symbol)
                .font(.system(size: Layout.emptyIcon, weight: .regular))
                .foregroundStyle(Palette.textMuted)
                .accessibilityHidden(true)
            Text(title)
                .font(TypeScale.lg)
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(TypeScale.sm)
                .foregroundStyle(Palette.textMuted)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.app(.primary))
                    .padding(.top, Space.xs)
            }
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Toast

struct Toast: View {
    let text: String
    var symbol: String = "checkmark.circle.fill"
    var tint: Color = Palette.accent

    var body: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text)
                .font(TypeScale.sm)
                .foregroundStyle(Palette.text)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Haptics

enum Haptics {
    static func setCompleted() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func record() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func restDone() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

/// Dismisses the keyboard from anywhere (the keyboard "Done" button).
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
