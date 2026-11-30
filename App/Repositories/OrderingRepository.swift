import Foundation
import GRDB

// Reordering inside a workout (S09) and idle-workout detection (fix from user reviews).

extension AppDatabase {
    /// Puts the workout's exercises in the given order (ids not listed keep their relative order at the end).
    func reorderExercises(workoutId: String, ids: [String]) throws {
        try writer.write { db in
            let items = try WorkoutExercise.filter(Column("workout_id") == workoutId).order(Column("position")).fetchAll(db)
            let rank = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
            let sorted = items.enumerated().sorted {
                (rank[$0.element.id] ?? ids.count + $0.offset) < (rank[$1.element.id] ?? ids.count + $1.offset)
            }.map(\.element)
            for (i, var e) in sorted.enumerated() where e.position != i {
                e.position = i
                try e.update(db)
            }
            try Self.touch(db, workoutId)
        }
    }

    /// Moves a set up (-1) or down (+1) within its exercise.
    func moveSet(_ setId: String, by offset: Int) throws {
        try writer.write { db in
            guard let set = try WorkoutSet.fetchOne(db, key: setId) else { return }
            var sets = try WorkoutSet.filter(Column("workout_exercise_id") == set.workoutExerciseId)
                .order(Column("position")).fetchAll(db)
            guard let from = sets.firstIndex(where: { $0.id == setId }), sets.indices.contains(from + offset) else { return }
            sets.swapAt(from, from + offset)
            for (i, var s) in sets.enumerated() where s.position != i {
                s.position = i
                try s.update(db)
            }
        }
    }
}

extension WorkoutBundle {
    /// The last thing that happened in the workout: the latest ticked set, else its start.
    var lastActivity: Date {
        allSets.compactMap(\.completedAt).max() ?? workout.startTime
    }
}
