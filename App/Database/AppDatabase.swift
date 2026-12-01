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
            // Columns of schema v1 only; `v4-ranked-catalog` adds and fills the ranking columns.
            try Seed.insertBasic(db)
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
        migrator.registerMigration("v4-ranked-catalog") { db in
            // Ranked catalogue (40 exercises with strength standards) and the body weight of each workout.
            try db.execute(sql: """
                ALTER TABLE exercise_template ADD COLUMN weight_input_mode TEXT NOT NULL DEFAULT 'total'
                  CHECK (weight_input_mode IN ('total','per_hand','unilateral','bodyweight_plus_added'));
                ALTER TABLE exercise_template ADD COLUMN bw_multiplier REAL NOT NULL DEFAULT 0 CHECK (bw_multiplier >= 0);
                ALTER TABLE exercise_template ADD COLUMN is_ranked INTEGER NOT NULL DEFAULT 0 CHECK (is_ranked IN (0,1));
                ALTER TABLE workout ADD COLUMN bodyweight_kg REAL CHECK (bodyweight_kg IS NULL OR bodyweight_kg > 0);
                """)
            try Self.backfillBodyweight(db)
            // Old built-in ids move onto the catalogue ids that replace them; the other old built-ins
            // become custom exercises when history uses them, and are deleted otherwise.
            let merged = try Seed.mergeLegacyIds(db)
            try Seed.sync(db)
            // New 1RM formula and effective loads: every record is recomputed once.
            let used = try String.fetchAll(db, sql: "SELECT DISTINCT exercise_template_id FROM workout_exercise")
            for id in Set(used).union(merged) {
                try Self.rebuildRecords(db, templateId: id)
            }
        }
        return migrator
    }

    /// Re-syncs the built-in exercises whenever an app update ships a different ranked catalogue
    /// or aliases file, then rebuilds the records of the catalogue exercises (input modes may have changed).
    private static func syncLibraryIfChanged(_ db: Database) throws {
        let text = try Seed.bundledFingerprintText()
        let hash = String(fnv1a(text), radix: 16)
        let stored = try String.fetchOne(db, sql: "SELECT value FROM app_meta WHERE key = 'seed_hash'")
        guard stored != hash else { return }
        try Seed.sync(db)
        for e in try Seed.catalog().exercises {
            try rebuildRecords(db, templateId: e.id)
        }
        try db.execute(sql: "INSERT OR REPLACE INTO app_meta (key, value) VALUES ('seed_hash', ?)", arguments: [hash])
    }

    /// Body weight used for a workout's ranked scores when none was confirmed at save time:
    /// the last weigh-in on or before its day, else the first weigh-in ever. SQL expression;
    /// `w` is the workout table alias.
    static let workoutBodyweightSQL = """
        COALESCE(w.bodyweight_kg,
          (SELECT b.weight_kg FROM body_measurement b
             WHERE b.weight_kg IS NOT NULL AND b.date <= date(w.start_time, 'localtime') ORDER BY b.date DESC LIMIT 1),
          (SELECT b.weight_kg FROM body_measurement b WHERE b.weight_kg IS NOT NULL ORDER BY b.date ASC LIMIT 1))
        """

    /// Fills `workout.bodyweight_kg` for finished workouts saved before it existed.
    static func backfillBodyweight(_ db: Database) throws {
        try db.execute(sql: """
            UPDATE workout AS w SET bodyweight_kg = \(workoutBodyweightSQL)
            WHERE w.is_in_progress = 0 AND w.bodyweight_kg IS NULL
            """)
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
