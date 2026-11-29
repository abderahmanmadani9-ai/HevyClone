# Recon map: Hevy (iOS, built as an IPA on GitHub Actions)

Scope: the core loop: exercise library, routines (with folders), live workout
logging (sets, set types, supersets, RPE, rest timer, plate and warm-up
calculators), workout history, personal records and progress charts.
Social feed, coaching, Hevy Trainer and the paywall are out of scope.
For: personal use (one user, one iPhone, no commercial goal).
Date: 2026-11-29

Platform note: the user is on Windows, so the IPA is compiled on a GitHub
Actions macOS runner and sideloaded (AltStore / Sideloadly / a free or paid
Apple ID). That rules out a server for v1: the clone is local-first, data on
the phone. With a free Apple ID the app must be re-signed every 7 days and
some capabilities (push, iCloud, App Groups for widgets) may be unavailable;
local notifications work without them. replica-architect should confirm
which entitlements the chosen signing route allows.

## Sources

| # | source | URL | notes |
| --- | --- | --- | --- |
| 1 | marketing / feature page: track workouts | https://www.hevyapp.com/features/track-workouts/ | live workout screen, save screen, routines, set types, supersets, notes |
| 2 | feature page: workout settings | https://www.hevyapp.com/features/workout-settings/ | the 12 workout settings |
| 3 | feature page: exercise programming options | https://www.hevyapp.com/features/exercise-programming-options/ | add exercise, rep ranges, duration, RPE, per-exercise menu |
| 4 | feature page: gym progress | https://www.hevyapp.com/features/gym-progress/ | statistics, calendar, streak, measurements, monthly report |
| 5 | feature page: exercise performance | https://www.hevyapp.com/features/exercise-performance/ | per-exercise summary, records, history, strength level |
| 6 | feature page: live PR | https://www.hevyapp.com/features/live-pr/ | the live PR types |
| 7 | feature page: warm-up set calculator | https://www.hevyapp.com/features/warm-up-set-calculator/ | warm-up method, rounding (formula values not published) |
| 8 | feature page: workout log | https://www.hevyapp.com/features/workout-log/ | save screen, post-save summary, history list actions |
| 9 | feature page: rest timer | https://www.hevyapp.com/features/workout-rest-timer/ | per-exercise timer, auto-start, default |
| 10 | help center: rest timer | https://help.hevyapp.com/hc/en-us/articles/35385404949143-Rest-Timer-Default-Rest-Timer-How-to-Add-Adjust-Volume-and-Sound | +15 / -15 s, default only applies to untouched exercises |
| 11 | help center: Hevy Pro | https://help.hevyapp.com/hc/en-us/articles/35119778922263-Hevy-Pro-Subscription-How-to-get-Pro-and-What-Does-It-Include | free limits: 4 routines, 7 custom exercises, 3 months of graphs |
| 12 | public API docs | https://developers.hevy.com/docs | data model, field names and enums (read in the browser, OAS 0.0.1) |
| 13 | App Store listing | https://apps.apple.com/app/id1458862350 | screenshots, Dynamic Island, widgets, pricing |
| 14 | screen gallery (third party) | https://screensdesign.com/apps/hevy-workout-tracker-gym-log/?vs=212387 | onboarding, empty states, modals (captions only; most images locked) |
| 15 | help center: features overview | https://help.hevyapp.com/hc/en-us/articles/33106320824727 | returned 403, not read |
| 16 | the user's own account | (not used yet) | the user can screenshot their own Hevy app into `replica/screens/` to fill gaps |

`replica/screens/` is empty: no screenshots were downloaded. If you use Hevy
yourself, drop your own phone screenshots there (reference only, never shipped).

## Core loop

Open the app, start a routine (or an empty workout), tick off sets while the
rest timer runs and the previous session's numbers sit beside each set, finish,
and see the PRs and progress that session added.

## Screens

| ID | screen | route / how to reach | purpose | key components | states seen |
| --- | --- | --- | --- | --- | --- |
| S01 | Onboarding: units | first launch | pick weight (kg/lbs), distance (km/mi), body measurement (cm/in) units | segmented controls, primary button | default (kg, km, cm) |
| S02 | Workout tab (home) | tab bar: Workout | start a workout or a routine, manage routines | "Start Empty Workout" button, "New Routine" button, folder sections (collapsible), routine cards with exercise preview + "Start Routine", card menu (share, duplicate, edit, delete) | empty (no routines: example routines / tutorial card), filled, workout-in-progress banner |
| S03 | Routine editor | S02 > New Routine, or card menu > Edit | build a reusable template | title field, folder picker, exercise cards (notes, rest timer, set table with set type / weight / reps or rep range / time), "+ Add Set", "+ Add Exercise", per-exercise menu, Save | empty ("add exercise" prompt), filled, unsaved-changes confirm |
| S04 | Exercise picker / library | "+ Add Exercise" anywhere | find and add one or more exercises | search field, equipment filter, muscle filter, sections (Recent, Custom, All A-Z), multi-select checkmarks, "Add N exercises" button, "Create exercise" | filled, no search results, filters active |
| S05 | Create custom exercise | S04 > Create | add an exercise not in the library | name, equipment picker, primary muscle, secondary muscles (multi), exercise type picker, optional photo, Save | empty form, validation error (no name), duplicate-name confirm |
| S06 | Live workout | S02 > Start | log the session | header (stopwatch duration, volume, set count, Finish), exercise cards: title, note, rest timer row, set table (SET / PREVIOUS / KG / REPS / [RPE] / ✓), "+ Add Set", swipe-to-delete set, "+ Add Exercise", Settings, Discard workout | empty (0 metrics, add-exercise prompt), filled, set completed (row tinted), PR badge on set, minimised banner while browsing other tabs |
| S07 | Set type menu | tap the set number in S03 / S06 | change set type | sheet: Warm Up (W), Normal (number), Failure (F), Drop Set (D), Remove set | - |
| S08 | Exercise options menu | ⋯ on an exercise card | manage the exercise | sheet: Reorder, Replace, Add to superset, Add warm-up sets, Pin note, Weight unit, Remove | - |
| S09 | Reorder exercises | S08 > Reorder | drag exercises into order | list with drag handles, Done | - |
| S10 | Superset picker | S08 > Add to superset | group exercises | list of other exercises / existing supersets, colour tag per superset | - |
| S11 | Rest timer picker + running timer | rest row on a card; auto after ✓ | set per-exercise rest; count down | duration wheel (Off, 5 s steps), running overlay with remaining time, -15 / +15, Skip, progress bar | off, running, finished (sound + haptic + local notification) |
| S12 | Plate calculator | "Calculator" above keypad on a barbell weight field | show plates per side | target weight, bar weight picker, available plates toggles, plate diagram | exact, not reachable with available plates |
| S13 | Warm-up calculator | S08 > Add warm-up sets | insert warm-up sets for a working weight | target weight field, rows of % / reps (editable, add/remove), rounding, Insert | - |
| S14 | Finish / save workout | S06 > Finish | review and save | title, duration (editable), start date-time (editable), volume, sets, description, photo (optional), Save, Discard | blocked when no set is completed, "update routine?" prompt if structure changed vs. routine |
| S15 | Workout summary | after S14 Save | celebrate | workout ordinal ("workout #42"), streak (first workout of the week), new PRs list, duration / volume / sets, muscle split, Done | first-workout variant, no PRs |
| S16 | Profile / history | tab bar: Profile | see past workouts | stats header (workouts count, streak), weekly duration or volume chart, entry points to Statistics / Exercises / Measurements / Calendar, workout list newest first, workout card menu (Save as routine, Copy workout, Edit, Delete) | empty (no workouts), filled |
| S17 | Workout detail | S16 > tap a workout | read a finished session | title, date, duration, volume, sets, PR count, muscle split, per-exercise set table with PR badges, notes, Edit | - |
| S18 | Calendar | S16 > Calendar | see training days | month grid with trained days highlighted, year view, streak (weeks), "+" to log a past workout on a day | empty months |
| S19 | Exercise detail | tap an exercise name (S04, S06, S17) | per-exercise progress | tabs: Summary (chart with metric pills: heaviest weight, one-rep max, best set volume, session volume, total reps; range 3 m / 1 y / all), Records (personal bests + set records by rep count), History (per workout), How to (own text only) | empty (never performed) |
| S20 | Statistics | S16 > Statistics | overall analytics | last 7 days body map, set count per muscle group (weekly / monthly), muscle distribution (chart + body map), main exercises; range picker (30 d, 3 m, 1 y, all) | empty |
| S21 | Body measurements | S16 > Measurements | track weight and body measurements | list by date, add form (weight, fat %, 14 circumferences, optional photo), weight chart | empty (Add Measurement) |
| S22 | Settings | S16 > gear | preferences | Units, Workout settings (default rest timer, previous values source, warm-up calculator, warm-up sets in stats, keep awake, plate calculator, RPE tracking, smart superset scrolling, inline timer, live PR notification, sounds and volume), First day of week, Theme (system / light / dark), Export data (CSV), Delete all data | - |
| S23 | Duration / start time editor | tap the stopwatch in S06 or fields in S14 | correct the clock | duration wheel, date-time picker, pause/resume | - |
| S24 | Folder editor | S02 > New folder / folder menu | organise routines | name field, rename, delete (moves routines out), reorder | - |

## Flows

```
F01 Log a workout from scratch (quick start)
    S02 Start Empty Workout -> S06 + Add Exercise -> S04 pick -> S06 enter kg, reps, tick ✓ -> S11 rest runs -> ... -> Finish -> S14 Save -> S15
    happy path clicks (1 exercise, 1 set, typing excluded): 7 (start, add exercise, pick, add, ✓, finish, save)
    edge: finish with no completed set (blocked), app killed mid-workout (must restore), rest timer ends with app in background, unit switch mid-set

F02 Create a routine
    S02 New Routine -> S03 title -> + Add Exercise -> S04 multi-select -> S03 sets, rep range, rest -> Save -> S02
    happy path clicks: 6 + typing
    edge: unsaved changes on back, routine with no exercises (block save), folder deleted while editing

F03 Run a routine
    S02 Start Routine -> S06 (sets prefilled, PREVIOUS column filled) -> tick sets -> Finish -> S14 -> (S14 "update routine?" if exercises/sets changed) -> S15
    happy path clicks: 1 to start, 1 per set, 2 to finish
    edge: workout already in progress (resume or discard), exercise deleted since the routine was made

F04 Superset two or more exercises
    S06 ⋯ -> S08 Add to superset -> S10 pick -> S06 (cards share a colour, smart scrolling jumps between them on ✓)
    happy path clicks: 3
    edge: remove one exercise from a 2-exercise superset (dissolve it), reorder breaks adjacency

F05 Rest between sets
    S06 ✓ -> S11 overlay counts down -> -15/+15/Skip -> sound + haptic + notification at zero
    edge: timer Off for that exercise, app backgrounded, phone locked, second ✓ while timer is running (restart)

F06 Add warm-up sets
    S06 ⋯ -> S08 Add warm-up sets -> S13 target weight -> Insert -> S06 (W sets at top)
    happy path clicks: 3 + typing
    edge: duration or bodyweight exercise (option hidden), rounding to available plates

F07 Use the plate calculator
    S06 tap kg field on a barbell exercise -> Calculator -> S12
    edge: target below bar weight, not reachable with selected plates, lbs

F08 Review progress on one lift
    S16 / S06 / S17 tap exercise -> S19 Summary (pick metric, range) -> Records -> History -> S17
    happy path clicks: 2
    edge: exercise never logged, only warm-up sets logged (with warm-ups excluded from stats)

F09 Edit or delete a past workout
    S16 ⋯ -> Edit -> S06-style editor -> Save   |   ⋯ -> Delete -> confirm
    edge: PRs must be recalculated after edit/delete

F10 Turn a past workout into a routine, or repeat it
    S16 ⋯ -> Save as routine -> S03   |   ⋯ -> Copy workout -> S06
    happy path clicks: 2

F11 Log a workout after the fact
    S18 + on a day -> S06 editor with that start date -> Save
    edge: date in the future (block), overlapping another workout

F12 Create a custom exercise
    S04 Create -> S05 -> Save -> back in S04 with it selected
    edge: duplicate name, no primary muscle (stats can't place it)

F13 Change units and settings
    S16 gear -> S22 -> Units kg/lbs (all display converts; storage stays kg)

F14 Export my data
    S22 Export -> CSV of workouts (one row per set) -> iOS share sheet

F15 Log body measurements
    S21 Add -> form -> Save -> chart updates
    edge: one entry per date (second one edits it)
```

Number to beat: 7 taps to log a one-set workout from a cold start (F01).

## Components

| component | variants | states | used on |
| --- | --- | --- | --- |
| Button | primary (filled accent), secondary (grey fill), ghost/text, destructive | default, pressed, disabled, loading | all |
| Tab bar | Workout, Exercises/Statistics, Profile (3 tabs) | selected, workout-in-progress badge | root |
| Routine card | in folder, ungrouped | default, menu open, dragging | S02 |
| Folder section | collapsible | expanded, collapsed, empty | S02 |
| Exercise card | in routine editor, in live workout, read-only (detail) | default, in superset (colour bar), has note, has pinned note | S03, S06, S17 |
| Set row | normal, warm-up (W), failure (F), drop (D); columns weight/reps, reps only, duration, weight+duration, distance+duration, assisted (minus kg) | empty, prefilled (grey previous values), editing, completed (tinted + ✓), PR badge, swiped (delete visible) | S03, S06, S17 |
| Set type chip | W, number, F, D | - | set row |
| Number keypad accessory | with "Calculator", with RPE picker, next/previous field | - | S06 |
| RPE picker | 6, 7, 7.5 ... 10 | none selected | S06 |
| Rest timer row + overlay | row (shows "Rest: 1m 30s" / Off), floating overlay | off, running, finished | S06 |
| Bottom sheet / action sheet | menu list, picker, form | - | S07, S08, S10, S11, S12, S13, S23 |
| Search field | with filter chips | empty, typing, no results | S04 |
| Filter chip / pill | equipment, muscle, metric, range | selected, unselected | S04, S19, S20 |
| Exercise list row | with thumbnail placeholder, with checkmark (multi-select), with muscle subtitle | selected, unselected | S04 |
| Stat tile | duration, volume, sets, workouts, streak | - | S06 header, S14, S15, S16 |
| Line / bar chart | per-exercise metric over time, weekly duration/volume, set count per muscle | empty, filled, single point | S16, S19, S20, S21 |
| Body map | front/back muscle highlight by intensity | none trained, some | S15, S20 |
| Calendar grid | month, year | trained day, today, future | S18 |
| PR badge / record row | 1RM, heaviest, best set volume, most reps, longest duration | new (highlighted) | S06, S15, S17, S19 |
| Toast / banner | PR achieved, workout saved, resume workout | - | S06, S02 |
| Confirm dialog | discard workout, delete routine, delete workout, update routine? | - | many |
| Empty state | illustration (original) + text + primary action | - | S02, S04, S06, S16, S19, S20, S21 |
| Form fields | text, number (decimal), date-time, wheel picker, toggle, segmented | default, focused, error | S03, S05, S14, S21, S22 |

## Inferred data model

Field names follow Hevy's public API where it documents them (source 12);
the clone may rename freely. All weights stored in kg, distances in metres,
durations in seconds; units are display-only.

```
UserSettings  weight_unit (kg | lbs), distance_unit (kilometers | miles),
              measurement_unit (cm | in), first_day_of_week, theme (system | light | dark),
              default_rest_seconds (null = off), previous_values_source (any | same_routine),
              rpe_enabled, plate_calculator_enabled, warmup_calculator_enabled,
              warmup_formula (json: [{percent, reps}]), plate_rounding_kg, dumbbell_rounding_kg,
              include_warmups_in_stats, keep_awake, smart_superset_scroll, inline_timer,
              live_pr_enabled, sound_volume (off | low | normal | high), available_plates (json), bar_weight_kg
              evidence: S01, S22, sources 2, 7, 12 (UserInfo.weight_unit, distance_unit)
              confidence: high (fields), guess (warmup_formula shape)

ExerciseTemplate  id, title, type, primary_muscle_group, secondary_muscle_groups [],
                  equipment, is_custom, thumbnail_url (clone: own image or none), instructions (clone: own text)
    type: weight_reps | reps_only | bodyweight_reps | bodyweight_assisted_reps | duration |
          weight_duration | distance_duration | short_distance_weight
    muscle groups: abdominals, shoulders, biceps, triceps, forearms, quadriceps, hamstrings, calves,
          glutes, abductors, adductors, lats, upper_back, traps, lower_back, chest, cardio, neck, full_body, other
    equipment: none, barbell, dumbbell, kettlebell, machine, plate, resistance_band, suspension, other
              evidence: source 12 (ExerciseTemplate, CustomExerciseType, MuscleGroup, EquipmentCategory), S05
              confidence: high

RoutineFolder  id, index, title, created_at, updated_at
              evidence: source 12, S02
              confidence: high

Routine  id, title, folder_id (nullable), index (guess), notes (guess), created_at, updated_at
              evidence: source 12, S02, S03
              confidence: high (index/notes: guess)

RoutineExercise  id, routine_id, index, exercise_template_id, superset_id (nullable int), rest_seconds (nullable),
                 notes
              evidence: source 12 (PostRoutinesRequestExercise)
              confidence: high

RoutineSet  id, routine_exercise_id, index, type (normal | warmup | dropset | failure),
            weight_kg, reps, rep_range_start, rep_range_end, distance_meters, duration_seconds, custom_metric
              evidence: source 12 (PostRoutinesRequestSet with rep_range), source 3
              confidence: high

Workout  id, title, routine_id (nullable), description, start_time, end_time, media [] (clone: max 3 local photos),
         created_at, updated_at, is_in_progress (clone-only, for crash restore)
              evidence: source 12 (Workout), S14, source 8
              confidence: high

WorkoutExercise  id, workout_id, index, title (snapshot), exercise_template_id, superset_id, rest_seconds, notes
              evidence: source 12 (Exercise)
              confidence: high

WorkoutSet  id, workout_exercise_id, index, type (normal | warmup | dropset | failure),
            weight_kg, reps, distance_meters, duration_seconds, rpe (6-10, halves), custom_metric,
            completed (bool; only completed sets are saved)
              evidence: source 12 (Set), source 8 ("only completed sets are shown")
              confidence: high

PinnedNote  exercise_template_id, text
              evidence: sources 1, 3 (pinned notes appear wherever the exercise is added)
              confidence: medium

PersonalRecord (derived, can be a cache table)  exercise_template_id, kind, value, workout_id, set_id, achieved_at
    kind: best_1rm | heaviest_weight | best_set_volume | best_session_volume | most_reps | most_reps_session |
          longest_duration | longest_distance | rep_max (with reps = n)
              evidence: sources 5, 6
              confidence: high (kinds), guess (storage). 1RM formula not published: clone picks Epley.

BodyMeasurement  date (unique), weight_kg, lean_mass_kg, fat_percent, neck_cm, shoulder_cm, chest_cm,
                 left_bicep_cm, right_bicep_cm, left_forearm_cm, right_forearm_cm, abdomen, waist, hips,
                 left_thigh, right_thigh, left_calf, right_calf, picture_url
              evidence: source 12 (BodyMeasurement; 409 on duplicate date), source 4
              confidence: high
```

Relationships: RoutineFolder 1-n Routine, Routine 1-n RoutineExercise 1-n RoutineSet,
Workout 1-n WorkoutExercise 1-n WorkoutSet, ExerciseTemplate 1-n RoutineExercise / WorkoutExercise,
Routine 1-n Workout (optional), ExerciseTemplate 1-n PersonalRecord, ExerciseTemplate 1-1 PinnedNote.
Exercise history (source 12 `/v1/exercise_history/{id}`) is a query over WorkoutSet joined to Workout, not a table.

Derived rules worth keeping (sources 4, 6, 8):
- Volume = weight × reps summed over completed sets (warm-ups excluded when that setting is off).
- No PR on the first time an exercise is ever logged.
- Streak = consecutive weeks (by first day of week) with at least one workout.
- Previous values: last completed set at the same index, from any workout or the same routine (setting).
- Default rest timer only applies to exercises whose rest was never set by hand.

## Feature matrix

See `features.csv`. Must: 30, should: 22, could: 9, skip: 12.

## Out of scope (cannot or should not be cloned)

- Hevy's exercise media: the 3D illustrations, videos and "How to" text are Hevy's content. The clone ships exercise names, muscles and equipment (generic facts) with its own short instructions or none.
- Hevy's name, logo, icons, colour scheme and copy, and the 26 pre-made programs in Explore (their content).
- Social: feed, follows, likes, comments, @ tags, public profiles, share cards. Out of slice, and the network of users is not cloneable anyway.
- Strength Level comparison against other trainees: needs Hevy's population data.
- Hevy Trainer / AI programming and coach features: out of slice.
- Pro paywall and subscriptions: personal use, nothing to sell.
- Apple Watch app, Wear OS, Strava sync: out of slice for v1 (Watch could come later).
- Push notifications from a server: no server; local notifications only.

## Size

Screens 24, flows 15, entities 11 (2 derived). Hard parts:
1. Live workout engine: one in-progress workout that survives the app being killed, previous-value lookup, supersets with smart scrolling, set types, unit conversion, PR detection on every ✓.
2. Rest timer that keeps working when the phone is locked: local notification scheduled at ✓, plus a Live Activity / Dynamic Island if the signing route allows the widget extension.
3. Shipping an IPA from Windows: GitHub Actions macOS runner, signing/sideloading, 7-day re-sign with a free Apple ID, entitlements that may not be available.
4. Statistics: per-exercise metrics, muscle set counts and body map over date ranges, fast enough on years of data (Swift Charts + precomputed records).

Size: M (a few weeks) for a native SwiftUI, local-only app. Not a pixel-perfect copy: the goal is the same loop, your own look.
