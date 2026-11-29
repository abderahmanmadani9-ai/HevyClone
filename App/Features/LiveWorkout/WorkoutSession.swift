import Foundation
import Observation
import UserNotifications

/// App-wide state for the workout in progress (S06) and the settings it depends on.
/// Every change is written to the database at once, so closing the app never loses a set.
@Observable
final class WorkoutSession {
    let db: AppDatabase

    /// The workout in progress, or nil.
    private(set) var bundle: WorkoutBundle?
    private(set) var settings: AppSettings
    /// The live workout screen is open.
    var isPresented = false
    var errorMessage: String?
    /// Bumped when history changes, so lists reload.
    private(set) var historyVersion = 0

    // Rest timer
    private(set) var restEndsAt: Date?
    private(set) var restTotalSeconds = 0
    private(set) var restExerciseId: String?
    @ObservationIgnored private var restTask: Task<Void, Never>?

    init(db: AppDatabase) {
        self.db = db
        self.settings = (try? db.settings()) ?? AppSettings(
            weightUnit: .kg, distanceUnit: .km, defaultRestSeconds: 90,
            includeWarmupsInStats: false, keepAwake: true, updatedAt: Date())
        reload()
        restoreRest()
    }

    // MARK: Derived values

    var volumeKg: Double {
        Metrics.volume(of: bundle?.allSets ?? [], includeWarmups: settings.includeWarmupsInStats)
    }

    var completedSetCount: Int {
        Metrics.countedSets(bundle?.allSets ?? [], includeWarmups: settings.includeWarmupsInStats)
    }

    /// What an empty row should show and use when ticked: the same set last time
    /// (warm-ups matched to warm-ups), else the filled set just above it.
    func suggestion(for set: WorkoutSet, in exercise: WorkoutExerciseBundle) -> WorkoutSet? {
        previousMatch(for: set, in: exercise) ?? setAbove(set, in: exercise)
    }

    func previousMatch(for set: WorkoutSet, in exercise: WorkoutExerciseBundle) -> WorkoutSet? {
        let isWarmup = set.type == .warmup
        let group = exercise.sets.filter { ($0.type == .warmup) == isWarmup }
        let previousGroup = exercise.previous.filter { ($0.type == .warmup) == isWarmup }
        guard let index = group.firstIndex(where: { $0.id == set.id }), index < previousGroup.count else { return nil }
        return previousGroup[index]
    }

    private func setAbove(_ set: WorkoutSet, in exercise: WorkoutExerciseBundle) -> WorkoutSet? {
        guard let i = exercise.sets.firstIndex(where: { $0.id == set.id }), i > 0 else { return nil }
        return exercise.sets[..<i].last { $0.isComplete(for: exercise.template.type) }
    }

    // MARK: Loading

    func reload() {
        perform { bundle = try db.activeWorkout() }
    }

    // MARK: Starting and ending

    func startEmptyWorkout() {
        perform {
            _ = try db.startEmptyWorkout()
            bundle = try db.activeWorkout()
            isPresented = true
        }
    }

    func discardAndStartNew() {
        discard()
        startEmptyWorkout()
    }

    /// Returns true when saved.
    @discardableResult
    func finish(title: String, notes: String?, start: Date, end: Date) -> Bool {
        guard let id = bundle?.workout.id else { return false }
        do {
            try db.finishWorkout(id: id, title: title, notes: notes, start: start, end: end)
            clearRest(persist: false)
            bundle = nil
            isPresented = false
            historyVersion += 1
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func discard() {
        guard let id = bundle?.workout.id else { return }
        perform {
            clearRest(persist: false)
            try db.discardWorkout(id: id)
            bundle = nil
            isPresented = false
        }
    }

    // MARK: Exercises

    func addExercises(_ templateIds: [String]) {
        guard let id = bundle?.workout.id, !templateIds.isEmpty else { return }
        perform {
            try db.addExercises(templateIds, to: id)
            bundle = try db.activeWorkout()
        }
    }

    func replaceExercise(_ exerciseId: String, with templateId: String) {
        perform {
            try db.replaceExercise(exerciseId, with: templateId)
            bundle = try db.activeWorkout()
        }
    }

    func removeExercise(_ exerciseId: String) {
        perform {
            if restExerciseId == exerciseId { clearRest(persist: true) }
            try db.removeExercise(exerciseId)
            bundle = try db.activeWorkout()
        }
    }

    func moveExercise(_ exerciseId: String, by offset: Int) {
        perform {
            try db.moveExercise(exerciseId, by: offset)
            bundle = try db.activeWorkout()
        }
    }

    func setNotes(_ text: String, for exerciseId: String) {
        updateExercise(exerciseId) { $0.notes = text.isEmpty ? nil : text }
    }

    /// nil or 0 turns the rest timer off for this exercise.
    func setRest(_ seconds: Int?, for exerciseId: String) {
        let value = (seconds ?? 0) > 0 ? seconds : 0
        updateExercise(exerciseId) { $0.restSeconds = value }
        if let templateId = exercise(exerciseId)?.template.id {
            perform { try db.rememberRest(value, forTemplate: templateId) }
        }
    }

    private func updateExercise(_ exerciseId: String, _ change: (inout WorkoutExercise) -> Void) {
        guard let i = bundle?.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        var item = bundle!.exercises[i].item
        change(&item)
        guard item != bundle!.exercises[i].item else { return }
        perform {
            try db.saveExercise(item)
            bundle?.exercises[i].item = item
        }
    }

    func exercise(_ exerciseId: String) -> WorkoutExerciseBundle? {
        bundle?.exercises.first { $0.id == exerciseId }
    }

    // MARK: Sets

    func addSet(to exerciseId: String) {
        guard let i = bundle?.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        perform {
            let set = try db.addSet(to: exerciseId)
            bundle?.exercises[i].sets.append(set)
        }
    }

    /// Saves typed values. Called on every keystroke; cheap because SQLite is local.
    func updateSet(_ set: WorkoutSet) {
        guard let found = indices(of: set.id) else { return }
        let (ei, si) = found
        guard bundle!.exercises[ei].sets[si] != set else { return }
        perform {
            try db.saveSet(set)
            bundle?.exercises[ei].sets[si] = set
        }
    }

    func setType(_ type: SetType, for setId: String) {
        guard let found = indices(of: setId) else { return }
        let (ei, si) = found
        var set = bundle!.exercises[ei].sets[si]
        set.type = type
        updateSet(set)
    }

    func deleteSet(_ setId: String) {
        guard let found = indices(of: setId) else { return }
        let (ei, si) = found
        perform {
            try db.deleteSet(setId)
            bundle?.exercises[ei].sets.remove(at: si)
        }
    }

    /// Ticks or unticks a set. An empty row takes last time's values; a row that still has
    /// empty fields can't be ticked. Ticking starts the exercise's rest timer.
    func toggleSet(_ setId: String) {
        guard let found = indices(of: setId) else { return }
        let (ei, si) = found
        let exercise = bundle!.exercises[ei]
        var set = exercise.sets[si]
        let type = exercise.template.type
        if set.completed {
            set.completed = false
            set.completedAt = nil
        } else {
            if !set.isComplete(for: type), let hint = suggestion(for: set, in: exercise) {
                set.fillMissing(from: hint)
            }
            guard set.isComplete(for: type) else {
                Haptics.error()
                return
            }
            set.completed = true
            set.completedAt = Date()
        }
        perform {
            try db.saveSet(set)
            bundle?.exercises[ei].sets[si] = set
        }
        if set.completed {
            Haptics.setCompleted()
            if let rest = exercise.item.restSeconds, rest > 0 {
                startRest(seconds: rest, exerciseId: exercise.id)
            }
        }
    }

    private func indices(of setId: String) -> (Int, Int)? {
        guard let exercises = bundle?.exercises else { return nil }
        for (ei, e) in exercises.enumerated() {
            if let si = e.sets.firstIndex(where: { $0.id == setId }) { return (ei, si) }
        }
        return nil
    }

    // MARK: Rest timer

    func startRest(seconds: Int, exerciseId: String) {
        restTotalSeconds = seconds
        setRestEnd(Date().addingTimeInterval(TimeInterval(seconds)), exerciseId: exerciseId)
    }

    func adjustRest(by delta: Int) {
        guard let end = restEndsAt else { return }
        let newEnd = end.addingTimeInterval(TimeInterval(delta))
        if newEnd <= Date() {
            skipRest()
        } else {
            restTotalSeconds = max(1, restTotalSeconds + delta)
            setRestEnd(newEnd, exerciseId: restExerciseId)
        }
    }

    func skipRest() {
        clearRest(persist: true)
    }

    private func restFinished() {
        Haptics.restDone()
        clearRest(persist: true)
    }

    private func clearRest(persist: Bool) {
        restTask?.cancel()
        restTask = nil
        RestNotifications.cancel()
        restEndsAt = nil
        restExerciseId = nil
        if persist, let id = bundle?.workout.id {
            try? db.saveRest(workoutId: id, endsAt: nil, exerciseId: nil)
        }
    }

    private func setRestEnd(_ end: Date, exerciseId: String?) {
        restEndsAt = end
        restExerciseId = exerciseId
        if let id = bundle?.workout.id {
            try? db.saveRest(workoutId: id, endsAt: end, exerciseId: exerciseId)
        }
        let title = exerciseId.flatMap { exercise($0)?.template.title } ?? ""
        RestNotifications.schedule(at: end, exerciseTitle: title)
        scheduleRestTask(end)
    }

    private func scheduleRestTask(_ end: Date) {
        restTask?.cancel()
        restTask = Task { @MainActor [weak self] in
            let seconds = max(0, end.timeIntervalSinceNow)
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.restFinished()
        }
    }

    /// After a relaunch: pick the running rest timer back up from the database.
    private func restoreRest() {
        guard let w = bundle?.workout, let end = w.restEndsAt else { return }
        if end > Date() {
            restEndsAt = end
            restExerciseId = w.restExerciseId
            let configured = w.restExerciseId.flatMap { exercise($0)?.item.restSeconds } ?? 0
            restTotalSeconds = max(configured, Int(end.timeIntervalSinceNow.rounded(.up)))
            scheduleRestTask(end)
        } else {
            clearRest(persist: true)
        }
    }

    // MARK: Settings

    func updateSettings(_ new: AppSettings) {
        perform {
            try db.saveSettings(new)
            settings = new
            historyVersion += 1
        }
    }

    func noteHistoryChanged() { historyVersion += 1 }

    // MARK: Errors

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// The rest-over alert when the app is in the background or the phone is locked.
enum RestNotifications {
    static let identifier = "rest-timer"

    static func schedule(at date: Date, exerciseTitle: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let interval = date.timeIntervalSinceNow
        guard interval >= 1 else { return }
        // The first call asks for permission; later calls return the saved answer at once.
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest is over"
            content.body = exerciseTitle.isEmpty ? "Time for your next set." : "Next set: \(exerciseTitle)"
            content.sound = .default
            let remaining = max(1, date.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: remaining, repeats: false)
            center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
