# Build log

Milestone 1 (vertical slice), 2026-11-29. Nothing below has been compiled yet:
there is no Swift toolchain on the Windows PC, so the first GitHub Actions run is
the first compile. Expect a round of compiler fixes from that run's log.

| screen | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| shell (tabs, live cover, toasts, active-workout bar) | 2026-11-29 | done | — | — |
| design primitives + DesignGallery | 2026-11-29 | done | not yet seen on a device | — |
| S02 Workout home | 2026-11-29 | partial | routines and folders (stub card) | — |
| S04 Exercise picker | 2026-11-29 | done | "Create exercise" (S05) | — |
| S06 Live workout | 2026-11-29 | partial | supersets, RPE column, plate/warm-up calculators, drag reorder, swipe delete, PR badges | keeping typed text and stored kg in step when lbs rounding is involved |
| S07 Set type menu | 2026-11-29 | done | — | — |
| S08 Exercise options | 2026-11-29 | partial | superset, warm-up sets, pin note, per-exercise unit | — |
| S11 Rest timer | 2026-11-29 | done | custom sounds, Live Activity | surviving a kill: rest end stored in the workout row |
| S14 Finish / save | 2026-11-29 | done | photos, "update routine?" | — |
| S16 History | 2026-11-29 | partial | stats header, weekly chart, card menu (copy, save as routine, edit) | — |
| S17 Workout detail | 2026-11-29 | partial | edit, PR badges, muscle split | — |
| S22 Settings | 2026-11-29 | partial | theme, RPE, calculators, sounds, export, delete all data | — |
| S01, S03, S05, S09, S10, S12, S13, S15, S18-S21, S23, S24 | — | not started | stubs route to "Not built yet" where reachable | — |

Screenshots for replica-diff (`replica/clone-screens/`) can't be taken on Windows;
take them on the phone once the IPA is installed.

## Milestone 1 result, 2026-11-30

First GitHub Actions run passed: compiled, 15 unit tests green, IPA installed and checked
on the user's iPhone ("tout marche").

## Milestone 2, 2026-11-30

Renamed to **Forge** (display name; bundle id kept so the installed app updates in place),
original anvil icon (`replica/tools/make_icon.py`).

| screen | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| exercise library | 2026-11-30 | done | — | user couldn't find the bench press: names were equipment-first. Now movement-first + French search words; 37 added, 7 removed at the user's request (Arnold press, upright row, Russian twist, bench dip, dumbbell kickback, neck flexion/extension). Synced on update: used ones are archived, never lost |
| S02 Workout home | 2026-11-30 | done | drag reorder | — |
| S03 Routine editor | 2026-11-30 | done | supersets | — |
| S24 Folders | 2026-11-30 | partial | drag reorder | — |
| S05 Custom exercise | 2026-11-30 | done | photo | — |
| S19 Exercise detail | 2026-11-30 | done | how-to text, strength level (skip) | — |
| records engine | 2026-11-30 | done | — | "first session is a baseline" and rep maxes at a new rep count needed explicit rules |
| S06 live records | 2026-11-30 | done | — | — |
| S14 update routine | 2026-11-30 | done | — | — |
| S17 detail: edit, repeat, save as routine, badges | 2026-11-30 | done | photos | edit needed a snapshot to make Cancel possible, since every change is saved at once |

Milestone 2 CI: passed first time (27 tests), Forge IPA built.

## Milestone 3: should-haves, 2026-11-30

| screen | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| S10 Supersets (live + routines) | 2026-11-30 | done | drag reorder | rest only after the round, smart scroll to the next member |
| S06 RPE column, inline timer | 2026-11-30 | done | — | — |
| S12 Plate calculator | 2026-11-30 | done | collars, short/EZ bars | kg/lb plate sets stored in kg without drift |
| S13 Warm-up calculator | 2026-11-30 | done | — | — |
| S23 Start time | 2026-11-30 | done | pause | — |
| S15 Summary | 2026-11-30 | done | share card | — |
| S18 Calendar + F11 past workouts | 2026-11-30 | done | year view | Cancel must delete a new past workout; empty ones cleaned at launch |
| S20 Statistics | 2026-11-30 | done | body map (could) | — |
| S22 Settings (full) + F14 CSV export | 2026-11-30 | done | sound volume levels | — |

## Ranked module, Phase 1: 2026-12-01

Plan and decisions: [ranked-phase1.md](ranked-phase1.md). Written on Windows without a compiler: first verified by the "Build IPA" workflow.

| piece | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| StrengthEngine (load, capped Epley, score, 9 tiers, LP, muscles, GSR) | 2026-12-01 | done, not compiled yet | — | division bounds at 33.333 / 66.667 need exact float handling; test values come from `strength_reference.py` |
| Library: 179 → 40 ranked exercises (migration v4) | 2026-12-01 | done, not compiled yet | — | old ids merged (history, routines, notes); used leftovers become custom; renamed photos follow |
| Records and 1RM on effective load | 2026-12-01 | done, not compiled yet | — | pull-ups/dips reuse the assisted set type, so the sign of the typed weight had to follow the input mode |
| Logger: body weight on save, rank-up banner, catalogue rest | 2026-12-01 | done, not compiled yet | celebration screen (Phase 2) | — |
| ExerciseMediaFrame, fallback figure, MISSING_ASSETS.md | 2026-12-01 | done, not compiled yet | the 120 illustrations themselves | — |
| Status header, tab bar with + button, Ranks (Your Rank, Bodygraph list, Calculator) | 2026-12-01 | done, not compiled yet | SVG body graph, XP/level, daily streak (Phase 2) | — |

## Ranked module, Phases 2 and 3: 2026-12-01

| piece | date | status | missing | harder than expected |
| --- | --- | --- | --- | --- |
| Daily streak, XP/levels, quests (Home card, header) | 2026-12-01 | done, not compiled yet | — | XP is derived from history so edits and deletes stay consistent |
| Rank history: rank-ups, GSR over time chart | 2026-12-01 | done, not compiled yet | — | — |
| Ranked Bodygraph (16 zones, front/back) + muscle groups | 2026-12-01 | done, not compiled yet | — | — |
| Post-workout celebration (XP, level-up, rank-ups) | 2026-12-01 | done, not compiled yet | share card | — |
| Health Log 17 measurements | 2026-12-01 | done, not compiled yet | charts per measurement | — |
| CSV: Hevy-style and Strong-style export, Strong import | 2026-12-01 | done, not compiled yet | Strong files with `;` separators | Strong has no unit column: kg assumed unless the header says lbs |
| Plate calculator in Profile, PR history in History, PRO badges removed | 2026-12-01 | done, not compiled yet | — | — |

## Fixes: 2026-12-02

- CSV import: a workout name that comes back at least twice now becomes a routine (Hevy and Strong exports have no routines); workouts are linked to it.
- Tab bar: tapping the tab you are on, or Home from anywhere, goes back to its first screen (a past workout opened from Home stayed on screen).
- Editing an old workout no longer requires a body weight on save.
- Settings > Your data footer was showing in English after the CSV change; translation fixed.
- Tabs: the system TabView is gone (its hidden bar came back on pushed screens and swallowed taps on the custom bar); four stacks in a ZStack instead.
- Home and Settings: "Create routines from my history".
