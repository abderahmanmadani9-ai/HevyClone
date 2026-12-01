import Foundation
import GRDB

/// The one database. Every read and write in the app goes through its methods
/// (see the Repositories folder); views never run SQL.
final class AppDatabase {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
        try writer.write { db in
            try Self.syncLibraryIfChanged(db)
            try Self.deleteEmptyFinishedWorkouts(db)
        }
    }

    /// Internal (not private) so tests can build a database as an older app version left it.
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: try Self.bundledText("schema", ext: "sql"))
        }
        migrator.registerMigration("seed-library-v1") { db in
            try Seed.sync(db)
        }
        migrator.registerMigration("v2-app-meta") { db in
            try db.execute(sql: "CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
        }
        migrator.registerMigration("v3-profile-dark") { db in
            // Profile for BMI and relative strength; the app now defaults to its black theme.
            try db.execute(sql: """
                ALTER TABLE settings ADD COLUMN height_cm REAL CHECK (height_cm IS NULL OR height_cm BETWEEN 50 AND 260);
                ALTER TABLE settings ADD COLUMN birth_year INTEGER CHECK (birth_year IS NULL OR birth_year BETWEEN 1900 AND 2100);
                ALTER TABLE settings ADD COLUMN sex TEXT CHECK (sex IS NULL OR sex IN ('male','female','other'));
                UPDATE settings SET theme = 'dark' WHERE theme = 'system';
                """)
        }
        return migrator
    }

    /// Re-syncs the built-in exercises whenever an app update ships a different exercises.json.
    private static func syncLibraryIfChanged(_ db: Database) throws {
        let text = try bundledText("exercises", ext: "json")
        let hash = String(fnv1a(text), radix: 16)
        let stored = try String.fetchOne(db, sql: "SELECT value FROM app_meta WHERE key = 'seed_hash'")
        guard stored != hash else { return }
        try Seed.sync(db)
        try db.execute(sql: "INSERT OR REPLACE INTO app_meta (key, value) VALUES ('seed_hash', ?)", arguments: [hash])
    }

    /// Stable 64-bit FNV-1a (Swift's Hasher changes between launches).
    static func fnv1a(_ text: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            h ^= UInt64(byte)
            h = h &* 0x100000001b3
        }
        return h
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
