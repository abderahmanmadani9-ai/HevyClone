# Architecture: working name "Liftlog" (a rebuild of Hevy's core features)

Personal-use iOS app, local-first, compiled to an IPA on GitHub Actions from a
Windows PC and sideloaded. No server, no accounts, no payments. The name is a
placeholder until `/replica-brand`.

## Stack

| layer | choice | why |
| --- | --- | --- |
| app | SwiftUI, iOS 17+, Swift 6 | native gives the best rest timer, keyboard and haptics; iOS 17 brings Observation and mature Swift Charts |
| state | `@Observable` view models + a single `AppDatabase` | no extra architecture framework to learn |
| database | SQLite through GRDB.swift (one SPM dependency) | real SQL: indexes, foreign keys, check constraints, partial unique index, fast stats queries; `ValueObservation` refreshes views live |
| charts | Swift Charts | built in, covers line, bar and point charts |
| files | Application Support folder (exercise and workout photos) | local only, deleted with their rows |
| notifications | `UserNotifications`, local only | rest timer alert when the phone is locked; needs no push entitlement |
| auth | none | one user, one device |
| payments | none | personal use |
| email | none | — |
| jobs | none server side; on-device: rest notification scheduling, PR rebuild after edits | no server exists |
| project file | XcodeGen (`project.yml`) | the Xcode project is generated on the Mac runner, so you never edit a `.xcodeproj` on Windows |
| build | GitHub Actions `macos-latest` runner: `xcodegen` → `xcodebuild archive` with signing off → zip `Payload/` into an unsigned `.ipa` → uploaded as a workflow artifact (and attached to a GitHub Release on tags) | free for public repos, minutes-limited for private ones; no Mac needed |
| tests | Swift Testing unit tests on the iOS Simulator in the same workflow | covers PR engine, units, previous values, streak, plate maths |
| install | Sideloadly or AltStore on Windows re-signs the IPA with your Apple ID | free Apple ID: re-sign every 7 days, max 3 sideloaded apps, extensions count against the App ID limit; paid developer account ($99/yr): 1 year |

Repository layout:

```
project.yml                     XcodeGen spec (targets, Info.plist keys, SPM GRDB)
App/                            SwiftUI app sources
  Database/                     AppDatabase, migrations (schema.sql as v1), records
  Repositories/                 one type per area: Library, Routines, Workouts, History, Stats, Settings
  Domain/                       pure logic: RecordEngine, StrengthEngine (ranks), Units, calculators, Streak
  Features/<Screen>/            one folder per screen (S-IDs in file headers)
  Resources/ranked_exercises_male.json   the 40 ranked exercises with male strength standards
  Resources/ranked_exercise_aliases.json French search words, old titles, old id → new id
  Resources/ExerciseMedia/      exercise illustrations ({id}.webp, {id}_0/_1.webp; see MISSING_ASSETS.md)
Tests/                          Swift Testing
.github/workflows/ipa.yml       test + build + upload IPA
```

## Schema

Tables: 13 (see [schema.sql](schema.sql), SQLite dialect, applied by GRDB as migration `v1`).
Access rules: data-layer only. There is one user and one database file, so no
owner column; every read and write goes through a Repository type, and views
never run SQL. If sync is ever added, add `user_id` everywhere first.

| table | holds | key rules |
| --- | --- | --- |
| settings | one row of preferences | `id = 1` check |
| exercise_template | seeded + custom exercises | type, muscle, equipment checks; unique custom title; archived instead of deleted once used; `weight_input_mode`, `bw_multiplier`, `is_ranked` (v4) |
| exercise_secondary_muscle | secondary muscles | join table so muscle stats are one indexed query |
| routine_folder | folders | delete sets routines' folder to null |
| routine | routine headers | delete keeps past workouts (`set null`) |
| routine_exercise | exercises in a routine | template `on delete restrict` |
| routine_set | planned sets, rep ranges | range high ≥ low |
| workout | in-progress and finished sessions | **partial unique index: at most one in progress**; end ≥ start; rest timer end stored so it survives a kill; `bodyweight_kg` confirmed at save, used for ranked scores (v4) |
| workout_exercise | exercises in a session | template `on delete restrict` |
| workout_set | logged sets | RPE 6–10 in halves; `completed` flag |
| workout_media | up to 3 photos | position 0–2, unique per workout |
| personal_record | every record broken, with the set that broke it | current best = max per (exercise, kind, reps) |
| body_measurement | one entry per local date | date is the primary key (a second entry edits the first) |

Tested: the file loads in SQLite, a second in-progress workout is rejected,
RPE 7.3 is rejected, and deleting a used exercise is blocked.

Decisions written down rather than defaulted:
- All weights in kg (`REAL`, full precision), distances in metres, durations in seconds. kg/lbs is display only, so 225 lb round-trips exactly.
- Assisted exercises store negative weight (−20 kg = 20 kg of help) and are left out of volume.
- Uncompleted sets are saved while the workout runs (so nothing is lost), and deleted on Finish.
- Times are UTC text in GRDB's format (`YYYY-MM-DD HH:MM:SS.SSS`); calendar days, weeks and streaks are computed in the device's current time zone.
- 1RM = Epley on the effective load, `load × (1 + min(reps + RIR, 30) / 30)`, RIR = 10 − RPE (since v4, same formula as the ranks; before: 1–12 reps, 1 rep = the weight). Effective load: per hand × 2, body weight × multiplier + added load. Rules and ranks: [ranked-phase1.md](ranked-phase1.md).
- Muscle set counts: a set counts 1 for the primary muscle and 0.5 for each secondary muscle (our choice, adjustable).
- Default warm-up formula: 40 % × 10, 60 % × 5, 80 % × 3 (our choice; Hevy's is unpublished).

## API

There is no HTTP API. The "routes" are Repository methods, the only way the UI
touches data. All are local and the caller is always the device owner.

| method | does | input | output | flow |
| --- | --- | --- | --- | --- |
| `Settings.load / update(_:)` | read and write preferences | partial settings | `Settings` | F13 |
| `Library.search(text:, muscle:, equipment:)` | filtered, sorted exercise list with Recent and Custom sections | query | `[ExerciseRow]` | F01, F02 |
| `Library.createCustom(_:)` | add a custom exercise | title, type, muscles, equipment, photo? | `ExerciseTemplate` | F12 |
| `Library.update / archiveOrDelete(id)` | edit; delete if unused, else archive | id | — | F12 |
| `Library.setPinnedNote / setUnit / setRest(id, …)` | per-exercise memory | id, value | — | F03 |
| `Routines.list()` | folders with routines and exercise previews | — | `[FolderSection]` | F02, F03 |
| `Routines.save(_:)` | create or replace a routine with its exercises and sets in one transaction | `RoutineDraft` | `Routine` | F02 |
| `Routines.duplicate / delete(id)` | card menu | id | — | F02 |
| `Routines.saveFolder / deleteFolder / reorder` | folder management | — | — | F02 |
| `Routines.fromWorkout(workoutId)` | "Save as routine" | id | `RoutineDraft` | F10 |
| `Workouts.active()` | the in-progress workout, observed live | — | `ActiveWorkout?` | all logging |
| `Workouts.startEmpty(at:)` | new in-progress workout (fails if one exists) | start time | `Workout` | F01, F11 |
| `Workouts.start(routineId:)` | copy routine → workout, prefill sets | id | `Workout` | F03 |
| `Workouts.copy(workoutId:)` | start a new session like a past one | id | `Workout` | F10 |
| `Workouts.addExercises / replace / remove / reorder` | edit the running session | ids, positions | — | F01, F03 |
| `Workouts.addSet / updateSet / deleteSet / setType` | set editing, written immediately | set fields | — | F01 |
| `Workouts.completeSet(id)` | tick: mark done, detect live PRs, start rest timer, schedule notification | id | `[LivePR]`, rest end | F01, F05 |
| `Workouts.setSuperset(exerciseIds)` / `clearSuperset` | group exercises | ids | — | F04 |
| `Workouts.adjustRest(±15) / skipRest()` | change the running timer, reschedule notification | delta | rest end | F05 |
| `Workouts.previousValues(exerciseTemplateId, routineId?)` | last session's sets for the PREVIOUS column | ids | `[SetValues]` | F03 |
| `Workouts.insertWarmups(exerciseId, targetKg)` | warm-up calculator output as W sets | id, kg | — | F06 |
| `Workouts.finish(title:, description:, start:, end:, photos:)` | drop uncompleted sets, save, write PR rows, return summary | fields | `WorkoutSummary` or `.noCompletedSets` | F01 |
| `Workouts.routineDiff(workoutId)` + `Routines.applyFrom(workoutId)` | "Update routine?" prompt | id | diff / — | F03 |
| `Workouts.discard()` | delete the in-progress workout | — | — | F01 |
| `History.list(before:, limit:)` | finished workouts, newest first, paged | cursor | `[WorkoutCard]` | F09 |
| `History.detail(id)` | one workout with sets and PR badges | id | `WorkoutDetail` | F09 |
| `History.update(_:) / delete(id)` | edit or delete, then rebuild PRs for affected exercises | draft / id | — | F09 |
| `History.calendar(year:)` | trained days and week streak | year | `CalendarData` | F11 |
| `Stats.exerciseSummary(id, metric:, range:)` | chart points + records + set records by reps | id, metric, range | `ExerciseStats` | F08 |
| `Stats.exerciseHistory(id)` | sessions with that exercise | id | `[HistoryEntry]` | F08 |
| `Stats.muscleSetCounts(range:, grouping:)` | sets per muscle per week or month | range | series | S20 |
| `Stats.distribution(range:) / mainExercises(range:)` | muscle split, most logged | range | data | S20 |
| `Measurements.list / upsert(date:) / delete` | body measurements | fields | — | F15 |
| `Export.csv()` | one row per completed set → temp file for the share sheet | — | file URL | F14 |

Webhooks in: none. Webhooks out: none.
Jobs (on device): rest-timer local notification, scheduled at tick and cancelled on skip/adjust/finish;
PR rebuild for an exercise after a past workout is edited or deleted (one transaction, runs in the background on GRDB's writer).

## The parts that bite

- **Time zones and DST:** start and end are stored in UTC, so durations stay right across DST. Day, week and streak boundaries use the device's current time zone and `first_day_of_week`. A workout logged abroad may show on a different calendar day when you get home. That's accepted.
- **App killed mid-workout:** every edit is written to SQLite immediately and the rest end time lives in the `workout` row. On launch, `Workouts.active()` reopens the session, and the timer resumes from `rest_ends_at` (or shows "rest over" if that time has passed).
- **Race on "one workout at a time":** the partial unique index rejects a second in-progress workout even if two taps land at once. The UI catches the error and offers Resume / Discard.
- **Rest timer while the phone is locked:** iOS suspends the app, so the countdown is not the alert. A `UNTimeIntervalNotificationRequest` scheduled at tick is. Ask for notification permission at the first tick, not at launch.
- **PR correctness after edits:** records depend on history order. Editing or deleting an old workout rebuilds that exercise's PR rows from scratch in date order. Covered by unit tests, with no PR on an exercise's first log.
- **Previous values:** "the same set index from the last finished workout with this exercise" (optionally the same routine). Warm-ups are matched to warm-ups, other sets to other sets, so adding a warm-up doesn't shift everything.
- **Units:** convert only at the edge (input parse and display). Rounding for display is 0.1 kg or 0.1 lb, never in storage.
- **Search:** about 200 seeded exercises plus customs. A `LIKE` on a folded `search_key` is enough, so no FTS.
- **Stats speed:** years of sets is tens of thousands of rows, so indexed joins are fine. Charts query aggregates rather than loading sets into memory.
- **File size limits:** photos are re-encoded to HEIC/JPEG at most 2048 px before saving. Max 3 per workout, enforced by the schema.
- **Sideload signing (the biggest risk):** an unsigned IPA must be re-signed by Sideloadly or AltStore with your Apple ID. With a free account it expires every 7 days, and app extensions (Live Activity, widget) each use an App ID, with a limit of 10 per week. Keep v1 to a single app target with no extensions and no special entitlements (no HealthKit, iCloud or App Groups) until installing works end to end.
- **CI on GitHub:** macOS runners count 10× against private-repo minutes. A public repo, or building only on tag pushes, keeps it free. The Xcode version on the runner changes over time, so pin it with `maxim-lobanov/setup-xcode` if a build breaks.
- **Offline:** always offline, and that's fine. **Backups:** the database is in the app container, so deleting the app loses it. The CSV export is the backup in v1. An optional `.sqlite` export/import is a should-have worth adding.
- **GDPR / deletion:** "Delete all data" in settings drops and recreates the database and photo folder.
- **Content:** the seed library (`ranked_exercises_male.json`, 40 exercises with the strength standards the user supplied) uses generic exercise names, and no Hevy images, videos or instructions. The ranked screens use their own names, colours and badge artwork, not those of any existing app.

## Build order

1. **Vertical slice: prove the pipeline, then the loop (ugly is fine).**
   - First, a hello-world screen → GitHub Actions → IPA artifact → sideloaded onto your iPhone. Nothing else starts until this works.
   - Then S02 (Start Empty Workout only), S04 (search only), S06 (weight_reps only: add set, tick, stopwatch), S14 (save), S16 (plain list).
   - Tables: settings, exercise_template, workout, workout_exercise, workout_set.
   - Methods: `Library.search`, `Workouts.startEmpty / addExercises / addSet / updateSet / completeSet / finish / active`, `History.list`.
   - Done when: log a 3-set bench workout on your phone, kill the app mid-workout, reopen it, finish, and see it in history.
2. **Must-haves (30 rows), by area:**
   - Library: S04 filters + multi-select, S05 custom exercises, all 8 exercise types in the set row. Tables: exercise_secondary_muscle.
   - Routines: S03 editor, S02 cards and menu, `Workouts.start(routineId:)` with prefilled sets. Tables: routine, routine_exercise, routine_set.
   - Workout: set types (S07), PREVIOUS column, rest timer + local notification (S11), exercise menu with replace / remove / reorder (S08, S09), notes, discard.
   - History: S17 detail, edit and delete with PR rebuild.
   - Progress: PR engine (`personal_record`), S19 Summary chart, Records, History.
3. **Should-haves (22):**
   - Supersets + smart scrolling (S10), rep ranges, folders (S24), "update routine?" prompt, RPE, plate calculator (S12), warm-up calculator (S13), live PR toast.
   - Stopwatch edit (S23), pinned notes, settings screen (S22), post-save summary (S15), save-as-routine and copy, calendar + streak + backdated logging (S18), set records by reps, statistics (S20), CSV export.
4. **Could-haves (9):**
   - Body measurements + progress photos (S21, table body_measurement), workout photos (workout_media), body map art, theme, monthly report.
   - Then, only if the signing route allows extensions and entitlements: Live Activity / Dynamic Island, home-screen widget, Apple Health.
5. **Fixes from replica-entrepreneur:** once `/replica-entrepreneur` has read Hevy's reviews, its fixes go here.
