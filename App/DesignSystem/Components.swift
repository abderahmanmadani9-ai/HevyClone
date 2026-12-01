import SwiftUI
import UIKit

// MARK: - Card

/// Dark card on the dark background, 1 pt border, no shadow.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .strokeBorder(Palette.border, lineWidth: 1))
    }
}

/// Card with a 2 pt border in a tier colour (stat cards on the rank screens).
struct TierCardModifier: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        content
            .padding(Layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .strokeBorder(color, lineWidth: 2))
    }
}

/// Cards slide in once, one after another (40 ms apart). Skipped with Reduce Motion.
struct AppearModifier: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(duration: 0.35).delay(Double(min(index, 10)) * 0.04)) { shown = true }
            }
    }
}

/// A banner card with the accent gradient, for the one thing that matters on a screen.
struct HeroCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Palette.accent, Palette.accent.opacity(0.7)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .foregroundStyle(Palette.onAccent)
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
    func tierCard(_ color: Color) -> some View { modifier(TierCardModifier(color: color)) }
    func appear(_ index: Int) -> some View { modifier(AppearModifier(index: index)) }

    /// Screen background used by every root screen.
    func screenBackground() -> some View {
        background(Palette.bg.ignoresSafeArea())
    }
}

// MARK: - Section header

/// Section title: large, white, sentence case ("Muscle rankings", "New records").
struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(LocalizedStringKey(title))
            .font(TypeScale.lg)
            .foregroundStyle(Palette.text)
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
            Text(LocalizedStringKey(label))
                .font(TypeScale.xs)
                .foregroundStyle(Palette.textMuted)
        }
        .frame(maxWidth: boxed ? .infinity : nil, alignment: .leading)
        .padding(boxed ? Space.md : 0)
        .background(boxed ? Palette.surface : Color.clear,
                    in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
            .strokeBorder(boxed ? Palette.border : Color.clear, lineWidth: 1))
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
            Text(LocalizedStringKey(title))
            if showsClear && isSelected {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            } else if !isSelected {
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
        }
        .font(TypeScale.sm.weight(.semibold))
        .foregroundStyle(isSelected ? Palette.onAccent : Palette.text)
        .padding(.horizontal, Space.md)
        .frame(height: Layout.chipHeight + 4)
        .background(isSelected ? Palette.accent : Palette.surface2, in: Capsule())
        .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Palette.border, lineWidth: 1))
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
            Text(LocalizedStringKey(title))
                .font(TypeScale.lg)
                .foregroundStyle(Palette.text)
                .multilineTextAlignment(.center)
            Text(LocalizedStringKey(message))
                .font(TypeScale.sm)
                .foregroundStyle(Palette.textMuted)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(LocalizedStringKey(actionTitle), action: action)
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
            Text(LocalizedStringKey(text))
                .font(TypeScale.sm)
                .foregroundStyle(Palette.text)
                .lineLimit(2)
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
