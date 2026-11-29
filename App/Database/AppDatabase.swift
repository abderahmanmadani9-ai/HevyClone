import Foundation
import GRDB

/// The one database. Every read and write in the app goes through its methods
/// (see the Repositories folder); views never run SQL.
final class AppDatabase {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: try Self.bundledText("schema", ext: "sql"))
        }
        migrator.registerMigration("seed-library-v1") { db in
            try Seed.insertLibrary(db)
        }
        return migrator
    }

    static func bundledText(_ name: String, ext: String) throws -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).\(ext)"])
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
}

extension AppDatabase {
    /// The database file in Application Support. Opened once at launch.
    static let shared: AppDatabase = {
        do {
            let fm = FileManager.default
            let folder = try fm
                .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appendingPathComponent("Database", isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("liftlog.sqlite")
            let pool = try DatabasePool(path: url.path)
            return try AppDatabase(pool)
        } catch {
            // Without its database the app can do nothing useful. Fail loudly in development.
            fatalError("Could not open the database: \(error)")
        }
    }()

    /// An empty in-memory database with the schema and seed library. For tests and previews.
    static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue())
    }
}
