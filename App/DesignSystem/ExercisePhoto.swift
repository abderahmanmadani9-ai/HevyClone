import SwiftUI
import UIKit
import GRDB

/// Exercise photos: the user's own photo first, else the bundled public-domain photo
/// (free-exercise-db, Unlicense, see Resources/ExerciseImages/CREDITS.txt), else nothing.
enum ExercisePhotos {
    private static let cache = NSCache<NSString, UIImage>()

    static var folder: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        let url = base.appendingPathComponent("ExercisePhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func image(for template: ExerciseTemplate) -> UIImage? {
        let key = "\(template.id)|\(template.imagePath ?? "")" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        var image: UIImage?
        if let file = template.imagePath {
            image = UIImage(contentsOfFile: folder.appendingPathComponent(file).path)
        }
        if image == nil, let path = Bundle.main.path(forResource: "exercise_\(template.id)", ofType: "jpg") {
            image = UIImage(contentsOfFile: path)
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    static func hasBundledPhoto(_ templateId: String) -> Bool {
        Bundle.main.path(forResource: "exercise_\(templateId)", ofType: "jpg") != nil
    }

    /// Saves a photo picked by the user (resized to 1024 px) and returns its file name.
    static func save(_ data: Data, for templateId: String) throws -> String {
        guard let original = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        let maxSide: CGFloat = 1024
        let scale = min(1, maxSide / max(original.size.width, original.size.height))
        let size = CGSize(width: original.size.width * scale, height: original.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in original.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.8) else { throw CocoaError(.fileWriteUnknown) }
        let name = "\(templateId)-\(Int(Date().timeIntervalSince1970)).jpg"
        try jpeg.write(to: folder.appendingPathComponent(name), options: .atomic)
        return name
    }

    static func remove(_ file: String?) {
        guard let file else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
    }
}

extension AppDatabase {
    /// Sets (or clears, with nil) the user's own photo of an exercise, deleting the previous file.
    func setExercisePhoto(_ file: String?, forTemplate id: String) throws {
        let old = try writer.read { db in try String.fetchOne(db, sql: "SELECT image_path FROM exercise_template WHERE id = ?", arguments: [id]) }
        try writer.write { db in
            try db.execute(sql: "UPDATE exercise_template SET image_path = ?, updated_at = ? WHERE id = ?", arguments: [file, Date(), id])
        }
        if old != file { ExercisePhotos.remove(old) }
    }
}

/// A square exercise photo, or the equipment icon when there is none.
struct ExerciseThumb: View {
    let template: ExerciseTemplate
    var size: CGFloat = Layout.thumbSize

    var body: some View {
        Group {
            if let image = ExercisePhotos.image(for: template) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: template.equipment.symbol)
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(Palette.textMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.surface2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityHidden(true)
    }
}
