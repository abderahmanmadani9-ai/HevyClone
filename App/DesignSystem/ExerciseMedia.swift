import SwiftUI
import UIKit

/// Reference pictures of an exercise, all local. Lookup order:
/// 1. your own photo (custom exercises, or a photo you set on a built-in one);
/// 2. the bundled illustration `{id}_0.webp` / `{id}_1.webp` (start / end) or `{id}.webp`,
///    from App/Resources/ExerciseMedia (see MISSING_ASSETS.md);
/// 3. the older bundled photo `exercise_{id}.jpg`;
/// 4. nothing: `ExerciseMediaFrame` then draws the muscles it works and its equipment.
enum ExerciseMedia {
    private static let cache = NSCache<NSString, UIImage>()
    private static let missing = NSCache<NSString, NSNumber>()

    private static func bundled(_ name: String, ext: String = "webp") -> UIImage? {
        let key = "\(name).\(ext)" as NSString
        if let image = cache.object(forKey: key) { return image }
        if missing.object(forKey: key) != nil { return nil }
        guard let path = Bundle.main.path(forResource: name, ofType: ext), let image = UIImage(contentsOfFile: path) else {
            missing.setObject(NSNumber(value: true), forKey: key)
            return nil
        }
        cache.setObject(image, forKey: key)
        return image
    }

    /// Start and end of the movement when both illustrations exist, else one picture, else none.
    static func frames(for template: ExerciseTemplate) -> [UIImage] {
        if template.imagePath != nil, let own = ExercisePhotos.image(for: template) { return [own] }
        let pair = [0, 1].compactMap { bundled("\(template.id)_\($0)") }
        if !pair.isEmpty { return pair }
        if let single = bundled(template.id) { return [single] }
        if let legacy = ExercisePhotos.image(for: template) { return [legacy] }
        return []
    }

    /// The square picture for lists.
    static func thumbnail(for template: ExerciseTemplate) -> UIImage? {
        if template.imagePath != nil, let own = ExercisePhotos.image(for: template) { return own }
        return bundled(template.id) ?? bundled("\(template.id)_0") ?? ExercisePhotos.image(for: template)
    }

    /// True when the anatomical illustration (not only an older photo) ships for this id.
    static func hasIllustration(_ id: String) -> Bool {
        bundled(id) != nil || bundled("\(id)_0") != nil
    }

    static func hasTransparency(_ image: UIImage) -> Bool {
        switch image.cgImage?.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast: return true
        default: return false
        }
    }

    /// Muscles to colour on the fallback figure: primary 1, secondary 0.35.
    static func muscleValues(for template: ExerciseTemplate) -> [Muscle: Double] {
        guard let entry = template.catalogEntry else { return [template.primaryMuscle: 1] }
        var values: [Muscle: Double] = [:]
        for m in entry.secondaryMuscles { values[m.legacy] = 0.35 }
        for m in entry.primaryMuscles { values[m.legacy] = 1 }
        return values
    }

    static func equipmentSymbol(for template: ExerciseTemplate) -> String {
        template.catalogEntry?.equipment.symbol ?? template.equipment.symbol
    }
}

/// An exercise picture on a soft light card (never a raw white image on the dark background).
/// `size` gives a square thumbnail; without it the frame fills the width at 16:10.
struct ExerciseMediaFrame: View {
    let template: ExerciseTemplate
    var size: CGFloat? = nil
    var cornerRadius: CGFloat = 12
    /// 0 = start of the movement, 1 = end (when both exist).
    var frameIndex: Int = 0

    private var image: UIImage? {
        if size != nil { return ExerciseMedia.thumbnail(for: template) }
        let frames = ExerciseMedia.frames(for: template)
        return frames.isEmpty ? nil : frames[min(frameIndex, frames.count - 1)]
    }

    private var padding: CGFloat {
        guard let size else { return 12 }
        return max(2, min(12, size * 0.08))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
            if let image {
                ZStack {
                    if ExerciseMedia.hasTransparency(image) {
                        Rectangle().fill(RankColors.mediaDark)
                    } else {
                        RankColors.mediaLight
                    }
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(padding)
                }
            } else {
                fallback
            }
        }
        .modifier(MediaSizing(size: size))
        .clipShape(shape)
        .overlay(shape.stroke(RankColors.border, lineWidth: 1))
        .accessibilityHidden(true)
    }

    /// Mini body figure with the worked muscles, and the equipment icon.
    private var fallback: some View {
        ZStack(alignment: .bottomTrailing) {
            Rectangle().fill(RankColors.mediaDark)
            MuscleHeatmap(values: ExerciseMedia.muscleValues(for: template), tint: RankColors.accent, compact: true)
                .padding(padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Image(systemName: ExerciseMedia.equipmentSymbol(for: template))
                .font(.system(size: max(8, (size ?? 120) * 0.22), weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.8))
                .padding(max(2, (size ?? 120) * 0.06))
        }
    }

    private struct MediaSizing: ViewModifier {
        let size: CGFloat?

        @ViewBuilder
        func body(content: Content) -> some View {
            if let size {
                content.frame(width: size, height: size)
            } else {
                content
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .frame(minHeight: 200, maxHeight: 220)
            }
        }
    }
}

/// Quick look at an exercise from the live workout, without leaving it.
struct ExercisePreviewSheet: View {
    let template: ExerciseTemplate
    @State private var frame = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.md) {
                Text(template.title)
                    .font(TypeScale.xl)
                    .foregroundStyle(Palette.text)
                ExerciseMediaFrame(template: template, frameIndex: frame)
                if ExerciseMedia.frames(for: template).count > 1 {
                    Picker("Position", selection: $frame) {
                        Text("Start").tag(0)
                        Text("End").tag(1)
                    }
                    .pickerStyle(.segmented)
                }
                MusclesSummary(template: template)
            }
            .padding(Layout.screenMargin)
        }
        .screenBackground()
    }
}

/// Primary and secondary muscles and the equipment of an exercise, as text.
struct MusclesSummary: View {
    let template: ExerciseTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let entry = template.catalogEntry {
                row("Primary", entry.primaryMuscles.map(\.displayName))
                if !entry.secondaryMuscles.isEmpty {
                    row("Secondary", entry.secondaryMuscles.map(\.displayName))
                }
                row("Equipment", [entry.equipment.displayName])
            } else {
                row("Primary", [template.primaryMuscle.displayName])
                row("Equipment", [template.equipment.displayName])
            }
        }
    }

    private func row(_ label: LocalizedStringKey, _ values: [String]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(TypeScale.sm).foregroundStyle(Palette.textMuted)
            Spacer()
            Text(values.joined(separator: ", ")).font(TypeScale.sm.weight(.semibold)).foregroundStyle(Palette.text)
                .multilineTextAlignment(.trailing)
        }
    }
}
