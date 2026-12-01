import Foundation
import Observation
import UserNotifications
import AudioToolbox

/// State for one workout on screen: the one in progress (S06), or a finished one being edited (F09).
/// Every change is written to the database at once, so closing the app never loses a set.
/// Editing keeps a snapshot so Cancel can put the workout back as it was.
@Observable
final class WorkoutSession: Identifiable {
    let db: AppDatabase
    /// Set when this session edits a finished workout instead of the running one.
    let editingId: String?
    var isEditing: Bool { editingId != nil }

    private(set) var bundle: WorkoutBundle?
    private(set) var settings: AppSettings
    /// The live workout screen is open.
    var isPresented = false
    var errorMessage: String?
    /// Short message shown on the workout screen (live records).
    var banner: String?
    /// Bumped when history changes, so lists reload.
    private(set) var historyVersion = 0
    /// Records broken by sets ticked in this session, by set id.
    private(set) var liveRecords: [String: [RecordKind]] = [:]
    /// Ranked exercises whose rank went up with a set ticked in this session: the new rank, by set id.
    private(set) var liveRankUps: [String: Rank] = [:]
    /// Records held by the last saved workout (for the "saved" toast).
    private(set) var lastSavedRecordCount = 0
    /// The workout just saved from the live screen (opens the summary, S15).
    var lastSavedWorkoutId: String?
    /// Exercise the live screen should scroll to (smart superset scrolling).
    var scrollTarget: String?
    /// Editing a just-created past workout: Cancel deletes it instead of restoring it.
    let deleteOnCancel: Bool

    // Rest timer
    private(set) var restEndsAt: Date?
    private(set) var restTotalSeconds = 0
    private(set) var restExerciseId: String?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var historyBestsCache: [String: [RecordKey: RecordBest]] = [:]
    /// Best ranked score per exercise in earlier workouts (0 = never logged).
    @ObservationIgnored private var rankBestCache: [String: Double] = [:]
    /// Latest weigh-in, for live scores of body weight exercises (looked up once per session).
    @ObservationIgnored private var cachedBodyweight: Double??
    /// Past sessions (completed sets, oldest first) per exercise, for overload suggestions.
    @ObservationIgnored private var sessionHistoryCache: [String: [[WorkoutSet]]] = [:]
    @ObservationIgnored private var snapshot: WorkoutBundle?

    init(db: AppDatabase, editing workoutId: String? = nil, deleteOnCancel: Bool = false) {
        self.db = db
        self.editingId = workoutId
        self.deleteOnCancel = deleteOnCancel
        self.settings = (try? db.settings()) ?? .defaults
        reload()
        if isEditing {
            snapshot = bundle
        } else {
            restoreRest()
        }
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

    func routineDiffers() -> Bool {
        guard let bundle, bundle.workout.routineId != nil else { return false }
        return (try? db.workoutDiffersFromRoutine(bundle)) ?? false
    }

    // MARK: Loading

    func reload() {
        perform {
            if let editingId {
                bundle = try db.workoutDetail(id: editingId, withPrevious: true)
            } else {
                bundle = try db.activeWorkout()
            }
        }
    }

    // MARK: Starting and ending

    func startEmptyWorkout() {
        start { _ = try db.startEmptyWorkout() }
    }

    func startRoutine(_ routineId: String) {
        start { _ = try db.startWorkout(fromRoutine: routineId) }
    }

    func copyWorkout(_ workoutId: String) {
        start { _ = try db.startWorkout(copying: workoutId) }
    }

    private func start(_ make: () throws -> Void) {
        guard !isEditing else { return }
        perform {
            try make()
            liveRecords = [:]
            liveRankUps = [:]
            historyBestsCache = [:]
            rankBestCache = [:]
            cachedBodyweight = nil
            sessionHistoryCache = [:]
            bundle = try db.activeWorkout()
            isPresented = true
        }
    }

    func discardAndStartNew() {
        discard()
        startEmptyWorkout()
    }

    /// Body weight for this workout's scores: the one saved with it (editing), else the latest weigh-in.
    var bodyweightKg: Double? {
        if let saved = bundle?.workout.bodyweightKg { return saved }
        if cachedBodyweight == nil { cachedBodyweight = .some(try? db.latestBodyWeightKg()) }
        return cachedBodyweight ?? nil
    }

    /// The workout has at least one ranked exercise (its body weight is asked for on save).
    var hasRankedExercise: Bool {
        bundle?.exercises.contains { $0.template.isRanked } ?? false
    }

    /// Saves the running workout, or the edits of a finished one. Returns true when saved.
    @discardableResult
    func finish(title: String, notes: String?, start: Date, end: Date, updateRoutine: Bool = false,
                bodyweightKg: Double? = nil) -> Bool {
        guard let b = bundle else { return false }
        do {
            let removed = (snapshot?.templateIds ?? []).subtracting(b.templateIds)
            lastSavedRecordCount = try db.finishWorkout(id: b.workout.id, title: title, notes: notes,
                                                        start: start, end: end, bodyweightKg: bodyweightKg,
                                                        alsoRecompute: removed)
            if updateRoutine { try db.updateRoutine(fromWorkout: b.workout.id) }
            if !isEditing { lastSavedWorkoutId = b.workout.id }
            clearRest(persist: false)
            if !isEditing { bundle = nil }
            snapshot = nil
            liveRecords = [:]
            liveRankUps = [:]
            cachedBodyweight = nil
            isPresented = false
            historyVersion += 1
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func discard() {
        guard !isEditing, let id = bundle?.workout.id else { return }
        perform {
            clearRest(persist: false)
            try db.discardWorkout(id: id)
            bundle = nil
            liveRecords = [:]
            isPresented = false
        }
    }

    /// Editing only: puts the workout back as it was when editing started.
    func cancelEdits() {
        guard isEditing, let snapshot else { return }
        if deleteOnCancel {
            perform { try db.deleteWorkout(id: snapshot.workout.id) }
        } else {
            perform { try db.restoreWorkout(snapshot) }
        }
        self.snapshot = nil
    }

    // MARK: Supersets, warm-ups, start time

    func joinSuperset(_ exerciseId: String, with otherId: String) {
        perform {
            try db.joinSuperset(exerciseId, with: otherId)
            reload()
        }
    }

    func leaveSuperset(_ exerciseId: String) {
        perform {
            try db.leaveSuperset(exerciseId)
            reload()
        }
    }

    func insertWarmups(_ sets: [WarmupMath.WarmupSet], into exerciseId: String, steps: [WarmupStep]) {
        perform {
            try db.insertWarmups(sets, into: exerciseId)
            var s = settings
            s.warmupSteps = steps
            if s != settings {
                try db.saveSettings(s)
                settings = s
            }
            reload()
        }
    }

    func setStartTime(_ date: Date) {
        guard let id = bundle?.workout.id else { return }
        perform {
            try db.setStartTime(date, workoutId: id)
            reload()
        }
    }

    /// Superset members of an exercise, in workout order (just the exercise when not in one).
    func supersetMembers(of exerciseId: String) -> [WorkoutExerciseBundle] {
        guard let exercises = bundle?.exercises, let e = exercises.first(where: { $0.id == exerciseId }) else { return [] }
        guard let group = e.item.supersetGroup else { return [e] }
        return exercises.filter { $0.item.supersetGroup == group }
    }

    // MARK: Exercises

    func addExercises(_ templateIds: [String]) {
        guard let id = bundle?.workout.id, !templateIds.isEmpty else { return }
        perform {
            try db.addExercises(templateIds, to: id)
            reload()
        }
    }

    func replaceExercise(_ exerciseId: String, with templateId: String) {
        perform {
            try db.replaceExercise(exerciseId, with: templateId)
            reload()
        }
    }

    func removeExercise(_ exerciseId: String) {
        perform {
            if restExerciseId == exerciseId { clearRest(persist: true) }
            try db.removeExercise(exerciseId)
            reload()
        }
    }

    func moveExercise(_ exerciseId: String, by offset: Int) {
        perform {
            try db.moveExercise(exerciseId, by: offset)
            reload()
        }
    }

    func reorderExercises(_ ids: [String]) {
        guard let id = bundle?.workout.id else { return }
        perform {
            try db.reorderExercises(workoutId: id, ids: ids)
            reload()
        }
    }

    func moveSet(_ setId: String, by offset: Int) {
        perform {
            try db.moveSet(setId, by: offset)
            reload()
        }
    }

    /// The running workout has had no ticked set for hours (forgotten in the background).
    var looksAbandoned: Bool {
        guard !isEditing, let b = bundle else { return false }
        return Date().timeIntervalSince(b.lastActivity) > 3 * 3600
    }

    /// Saves a forgotten workout, ending it at its last ticked set.
    func finishAtLastActivity() {
        guard let b = bundle else { return }
        let end = max(b.lastActivity, b.workout.startTime.addingTimeInterval(60))
        finish(title: b.workout.title, notes: b.workout.notes, start: b.workout.startTime, end: end)
    }

    /// Next-step suggestion from last time (double progression). Uses the routine's rep range when there is one.
    func overloadSuggestion(for exercise: WorkoutExerciseBundle) -> Overload.Suggestion? {
        guard !isEditing else { return nil }
        let templateId = exercise.template.id
        if sessionHistoryCache[templateId] == nil {
            let workoutId = bundle?.workout.id
            sessionHistoryCache[templateId] = (try? db.writer.read { db in
                try AppDatabase.sessions(db, templateId: templateId, excludingWorkout: workoutId).map(\.sets)
            }) ?? []
        }
        guard let history = sessionHistoryCache[templateId], !history.isEmpty else { return nil }
        var range = Overload.defaultRange
        if let rid = bundle?.workout.routineId, let draft = try? db.routineDraft(id: rid),
           let planned = draft.exercises.first(where: { $0.template.id == exercise.template.id }), planned.usesRepRange,
           let low = planned.sets.compactMap(\.repLow).min(), let high = planned.sets.compactMap(\.repHigh).max(), high >= low {
            range = low...high
        }
        return Overload.analyze(history: history, type: exercise.template.type,
                                primary: exercise.template.primaryMuscle, equipment: exercise.template.equipment,
                                range: range, unit: settings.weightUnit)
    }

    /// Fills the empty working sets with the suggestion.
    func applySuggestion(_ s: Overload.Suggestion, to exerciseId: String) {
        guard let e = exercise(exerciseId) else { return }
        for set in e.sets where set.type != .warmup && !set.completed && set.weightKg == nil && set.reps == nil {
            var copy = set
            copy.weightKg = s.weightKg
            copy.reps = s.reps
            updateSet(copy)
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
        if set.completed { refreshRecords(for: set.id) }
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
            liveRecords[setId] = nil
            liveRankUps[setId] = nil
        }
    }

    /// Ticks or unticks a set. An empty row takes last time's values; a row that still has
    /// empty fields can't be ticked. Ticking starts the exercise's rest timer and checks for records.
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
            // Body weight + added load: an empty weight means body weight only.
            if exercise.template.weightInputMode == .bodyweightPlusAdded, set.weightKg == nil, set.reps != nil {
                set.weightKg = 0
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
            afterTick(in: exercise.id)
        }
        refreshRecords(for: setId)
    }

    /// After a tick: in a superset, go to the next exercise of the round without resting;
    /// rest once the round is done (after its last exercise). Otherwise just rest.
    private func afterTick(in exerciseId: String) {
        guard !isEditing, let exercise = exercise(exerciseId) else { return }
        let members = supersetMembers(of: exerciseId)
        let hasPending: (WorkoutExerciseBundle) -> Bool = { $0.sets.contains { !$0.completed } }
        if members.count > 1, let i = members.firstIndex(where: { $0.id == exerciseId }) {
            let later = members[(i + 1)...].first(where: hasPending)
            if let next = later {
                if settings.smartSupersetScroll { scrollTarget = next.id }
                return
            }
            if settings.smartSupersetScroll, let first = members.first(where: hasPending), first.id != exerciseId {
                scrollTarget = first.id
            }
        }
        if let rest = exercise.item.restSeconds, rest > 0 {
            startRest(seconds: rest, exerciseId: exerciseId)
        }
    }

    /// Recomputes the live records of one set (live workout only).
    private func refreshRecords(for setId: String) {
        guard !isEditing, settings.livePrEnabled, let found = indices(of: setId) else { return }
        let exercise = bundle!.exercises[found.0]
        let set = exercise.sets[found.1]
        let templateId = exercise.template.id
        let profile = exercise.template.loadProfile
        if historyBestsCache[templateId] == nil {
            historyBestsCache[templateId] = (try? db.historyBests(templateId: templateId, type: exercise.template.type,
                                                                   profile: profile, excludingWorkout: bundle?.workout.id)) ?? [:]
        }
        let earlier = exercise.sets.prefix(found.1).filter(\.completed)
        let kinds = RecordEngine.liveRecords(for: set, type: exercise.template.type,
                                             profile: profile, bodyweightKg: bodyweightKg,
                                             historyBests: historyBestsCache[templateId] ?? [:],
                                             earlierToday: Array(earlier))
        let had = liveRecords[setId] ?? []
        liveRecords[setId] = kinds.isEmpty ? nil : kinds
        if let rankUp = refreshRankUp(for: set, in: exercise, earlier: Array(earlier)) {
            Haptics.record()
            banner = String(localized: "Rank up · \(exercise.template.title) · \(rankUp.title)")
        } else if !kinds.isEmpty && Set(kinds) != Set(had) {
            Haptics.record()
            banner = String(localized: "New record · \(exercise.template.title) · \(kinds.map(\.badge).joined(separator: ", "))")
        }
    }

    /// A ranked exercise moves up a division or tier when a set beats the best score so far
    /// (earlier workouts and the sets above it today). The first time an exercise is logged sets its
    /// rank without a rank-up. Returns the new rank when this set has just become a rank-up.
    private func refreshRankUp(for set: WorkoutSet, in exercise: WorkoutExerciseBundle, earlier: [WorkoutSet]) -> Rank? {
        let had = liveRankUps[set.id]
        liveRankUps[set.id] = nil
        guard let entry = exercise.template.catalogEntry, let bw = bodyweightKg,
              let score = StrengthEngine.score(of: set, entry: entry, bodyweightKg: bw) else { return nil }
        let templateId = exercise.template.id
        if rankBestCache[templateId] == nil {
            rankBestCache[templateId] = (try? db.bestRankScore(templateId: templateId, excludingWorkout: bundle?.workout.id)) ?? 0
        }
        let todayBest = earlier.compactMap { StrengthEngine.score(of: $0, entry: entry, bodyweightKg: bw) }.max() ?? 0
        let before = max(rankBestCache[templateId] ?? 0, todayBest)
        guard before > 0, let oldRank = StrengthEngine.rank(score: before),
              let newRank = StrengthEngine.rank(score: score), oldRank < newRank else { return nil }
        liveRankUps[set.id] = newRank
        return had == newRank ? nil : newRank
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
        if settings.soundVolume != .off { AudioServicesPlaySystemSound(SystemSoundID(1005)) }
        clearRest(persist: true)
    }

    private func clearRest(persist: Bool) {
        restTask?.cancel()
        restTask = nil
        if restEndsAt != nil { RestNotifications.cancel() }
        restEndsAt = nil
        restExerciseId = nil
        if persist, !isEditing, let id = bundle?.workout.id {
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
            content.title = String(localized: "Rest is over")
            content.body = exerciseTitle.isEmpty ? String(localized: "Time for your next set.") : String(localized: "Next set: \(exerciseTitle)")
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
