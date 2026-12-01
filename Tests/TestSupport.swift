import Foundation
import GRDB
@testable import Liftlog

extension AppDatabase {
    /// In-memory database with the 40 ranked exercises, plus two custom exercises the older library
    /// had built in and that tests still need under their old ids: a timed one (`plank`) and a
    /// reps-only one (`push_up`).
    static func testDatabase() throws -> AppDatabase {
        let db = try AppDatabase.inMemory()
        try db.writer.write { d in
            let now = Date()
            let extras: [(String, String, ExerciseType, Muscle)] = [
                ("plank", "Plank", .duration, .abdominals),
                ("push_up", "Push-Up", .bodyweightReps, .chest),
            ]
            for (id, title, type, muscle) in extras {
                try ExerciseTemplate(id: id, title: title, type: type, primaryMuscle: muscle, equipment: .noEquipment,
                                     isCustom: true, instructions: nil, pinnedNote: nil, restSeconds: nil, archivedAt: nil,
                                     searchKey: ExerciseTemplate.searchKey(for: title), createdAt: now, updatedAt: now)
                    .insert(d)
            }
        }
        return db
    }
}
