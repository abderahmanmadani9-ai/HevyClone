# Components (SwiftUI)

Token names refer to [tokens.json](tokens.json), generated into `Tokens.swift`:
`Palette.*`, `Space.*`, `Radius.*`, `Layout.*`, `TypeScale.*`. Views never use
a raw colour, size or font. Icons are SF Symbols. All copy is written fresh.

Rules that apply to every component:
- Tap targets are at least 44 × 44 pt (`Layout.tapTargetMin`), including the set checkbox and set-type chip.
- Text uses Dynamic Type styles. Layouts must hold up at accessibility sizes: set rows wrap PREVIOUS under the inputs instead of truncating.
- One dark theme (violet-navy, light blue accent), whatever the phone's appearance: light and dark tokens carry the same values. Cards are `surface` with a 1 pt `border`, never a shadow.
- With Reduce Motion on, springs become fades.
- VoiceOver: every icon-only control has an `accessibilityLabel`, and custom controls expose a trait (`.isButton`, `.isSelected`) and a value.
- Pressed state = 0.96 scale + 0.85 opacity (`ButtonStyle`). Disabled = 0.4 opacity and no hit testing.
- Focus: hardware-keyboard focus uses the system focus ring. Text fields show `Palette.accent` 2 pt borders when focused.

---

```
Button
  variants  primary (bg accent, text on-accent)
            secondary (bg surface-2, text text)
            tinted (bg accent-subtle, text accent-text): "+ Add Set", "+ Add Exercise"
            ghost (no bg, text accent)
            destructive (bg danger, text on-danger); destructive-ghost (text danger)
  sizes     sm 32pt (chips row), md 44pt (default), lg 52pt (Finish, Save, Start Workout)
  states    default, pressed, disabled, loading (ProgressView replaces the icon; the label stays for VoiceOver)
  tokens    radius md (lg size: radius lg), font label, horizontal padding md, icon gap xs
  a11y      SwiftUI Button; loading sets .accessibilityValue("Loading"); destructive actions always confirm
  used on   all
```

```
MainTabBar
  tabs      Home (house.fill), Ranks (star.square.fill), centre + button, History (clock.arrow.circlepath), Profile (person.crop.circle)
  + button  rounded hexagon 48 × 48, bg accent, icon on-accent, raised 18 pt above the bar, accent glow;
            shows play.fill while a workout runs (opens it), else a menu: empty workout, routines, all routines
  states    selected (text), unselected (text at 50 %), workout running (+ becomes play)
  tokens    bg bg, top hairline border, labels 10 pt semibold
  a11y      each tab a button with .isSelected; + labelled "Start a workout" / "Back to the workout"
  used on   root (system tab bar hidden)
```

```
ActiveWorkoutBanner
  what      bar pinned above the tab bar while a workout runs and you are on another tab
  content   workout title, elapsed time (TypeScale.numeric), rest countdown if running, chevron
  states    running, resting (shows rest time in accent), paused
  tokens    bg surface, top border border, radius lg top corners, shadow pop
  a11y      one button: "Workout in progress, 32 minutes. Double-tap to open."
  used on   S02, S16, S17, S19, S20
```

```
RoutineCard
  content   title (label), exercise preview (sm, text-muted, max 2 lines: "Bench Press, Incline Row, …"),
            "Start" primary button full-width md, ⋯ menu (Share text, Duplicate, Edit, Delete)
  states    default, pressed, menu open, dragging (reorder mode: lifted, shadow pop)
  tokens    bg surface, radius lg, padding card-padding, gap card-gap
  a11y      card is a container; Start and ⋯ are separate buttons; ⋯ label "Routine options"
  used on   S02
```

```
FolderSection
  content   folder title (xs uppercase, text-muted), count, chevron, ⋯ (Rename, Delete)
  states    expanded, collapsed, empty ("No routines in this folder"), drop target while dragging
  a11y      header has .isHeader; toggle announces expanded/collapsed
  used on   S02
```

```
ExerciseCard
  variants  editor (routine, S03), live (S06), read-only (S17)
  content   header: exercise title (label, accent-text, tap opens S19), superset stripe on the left edge,
            ⋯ options; notes field (sm, placeholder "Add notes"); pinned note (sm, record colour, pin icon);
            rest row ("Rest 1:30" / "Rest off", timer icon, accent); SetTable; "+ Add Set" tinted md
  states    default, in superset (4pt stripe Palette.superset[n], "Superset" caption), has notes,
            collapsed while reordering
  tokens    bg surface, radius lg, padding card-padding
  a11y      title is a heading; ⋯ label "Options for Bench Press"
  used on   S03, S06, S17
```

```
SetTable / SetRow
  columns   SET (SetTypeChip) | PREVIOUS (text-muted, tap copies into the row) | weight (KG/LB) | REPS
            | RPE (only if enabled and not a duration exercise) | ✓
            column set depends on exercise type:
              weight_reps: kg + reps        reps_only / bodyweight_reps: reps
              bodyweight_assisted_reps: −kg + reps (header "-KG")
              duration: time (mm:ss)         weight_duration: kg + time
              distance_duration: km + time   short_distance_weight: kg + m
  states    empty (placeholders show previous values in text-muted)
            editing (focused field: 2pt accent border)
            completed (row bg success-subtle, ✓ filled success, inputs stay editable)
            record (small trophy in record colour after completion, row unchanged)
            swiped (trailing destructive "Delete")
            invalid (✓ disabled until the required fields have values; tapping it shakes the empty field)
  tokens    height set-row-height, column widths Layout.setCol*, inputs bg surface-2 radius md font numeric,
            header row xs text-muted
  keyboard  decimal pad for weight, number pad for reps; accessory bar: ◀ ▶ field navigation,
            "Plates" (barbell exercises with plate calculator on), RPE picker, Done
  a11y      each row is a group: "Set 2, 80 kilograms, 8 reps, completed". ✓ is a toggle button
            "Complete set 2". PREVIOUS button: "Use previous: 77.5 kilograms, 8 reps"
  used on   S03, S06, S17
```

```
SetTypeChip
  variants  normal (number, text), warmup ("W", warning), failure ("F", danger), drop ("D", info)
  states    default, pressed (opens S07 sheet)
  tokens    28pt circle in a 44pt hit area, font label, bg none
  a11y      "Set 1, warm-up. Double-tap to change set type."
  used on   SetRow
```

```
RestTimer
  variants  row (inside ExerciseCard: shows the configured rest), overlay (floating above the keyboard / bottom
            safe area while counting down)
  overlay   remaining time (TypeScale.lg numeric), progress bar (accent on surface-2), −15, +15, Skip
  states    off, running, almost done (last 5 s: progress bar turns warning), finished (haptic rest-done,
            sound per settings, overlay dismisses after 2 s)
  tokens    overlay bg surface, radius xl, shadow pop, padding md
  a11y      the countdown is announced at 30 s, 10 s and 0, not every second; buttons labelled
            "Subtract 15 seconds", "Add 15 seconds", "Skip rest"
  used on   S06, S11
```

```
DurationWheel
  what      picker sheet for the rest time (Off, 5 s steps to 5 min, then 30 s steps to 15 min) and for the
            workout duration in S23
  tokens    system wheel Picker in a sheet with a medium detent, Done primary button
  used on   S11, S23
```

```
WorkoutHeader (live)
  content   elapsed time (stat), volume (stat, unit), sets count (stat), Finish primary sm
  states    running, paused (time in text-muted with "Paused"), zero (all "0")
  tokens    StatTile ×3, sticky under the nav bar, bg bg
  a11y      the time updates at most once a minute for VoiceOver (accessibilityValue rounded)
  used on   S06
```

```
StatTile
  content   value (stat), label (xs, text-muted), optional delta (xs, success / danger with arrow)
  variants  inline (header), card (bg surface, radius lg, padding md)
  used on   S06, S14, S15, S16, S20
```

```
SearchField + FilterChips
  search    system .searchable, placeholder "Search exercises"
  chips     pill buttons: "Any equipment" / "Any muscle" open selection sheets; selected chip
            bg accent-subtle, text accent-text, with an × to clear
  states    empty, typing, no results (EmptyState with "Create '<query>'" action)
  tokens    chip height 32, radius pill, font sm 600, padding h sm
  a11y      chips are buttons with .isSelected when a filter is active
  used on   S04, S19 (metric pills), S20 (range pills)
```

```
ExerciseListRow
  content   thumbnail (40pt circle: custom photo, or SF Symbol for the equipment on surface-2),
            title (base), primary muscle (sm, text-muted), trailing checkmark when selected
  states    default, selected (checkmark accent, row bg accent-subtle), archived (hidden from search)
  multi     bottom bar button "Add 3 exercises" (primary lg), disabled at 0
  a11y      selection trait; "Bench Press, chest, selected"
  used on   S04
```

```
BottomSheet / ActionMenu
  variants  action list (S07, S08: rows with SF Symbol + label, destructive row in danger last),
            picker (S10, S11), form (S12, S13, S23)
  tokens    system .sheet with detents (.medium, .large), drag indicator visible, bg surface, radius xl
  a11y      system; the first row gets focus
  used on   S07, S08, S10, S11, S12, S13, S23
```

```
PlateDiagram
  what      the bar drawn horizontally with plates per side, scaled by plate weight, labels under each plate
  states    exact, closest possible ("Closest: 101.25 kg" in warning), below bar weight
  tokens    plates in Palette.superset colours by size order (decorative), bar text-muted
  a11y      text alternative: "Each side: 20, 10, 2.5 kilograms"
  used on   S12
```

```
WarmupEditor
  rows      percent field, reps field, computed weight (numeric, text-muted), delete
  actions   "+ Add step" tinted, "Reset to default" ghost, "Insert warm-up sets" primary lg
  used on   S13
```

```
Chart (Swift Charts)
  variants  line + points (per-exercise metric over time), bars (weekly duration / volume, sets per muscle)
  states    empty ("Log this exercise to see a chart"), single point (point only, no line), filled
  tokens    mark colour accent, record points in record colour, grid lines border, axis labels xs text-muted
  a11y      Swift Charts audio graph + accessibilityLabel per mark ("12 Nov, 100 kilograms")
  used on   S16, S19, S20, S21
```

```
BodyMap (could-have)
  what      front and back outline, muscle regions filled with accent at an opacity set by the share of sets
  art       drawn fresh as SVG paths in-house, never traced from another app
  a11y      paired with a list of muscles and set counts; the map itself is decorative
  used on   S15, S20
```

```
CalendarGrid
  content   month grid, weekday header from first_day_of_week, trained day = filled accent circle with
            on-accent day number, today = accent ring, future days text-muted
  variants  month (scrolling), year (12 mini months)
  states    empty month (still drawn), selected day (opens the workout or the backdate sheet)
  a11y      each day is a button: "Tuesday 24 November, 1 workout"
  used on   S18
```

```
RecordBadge / RecordRow
  badge     trophy.fill SF Symbol + short label ("1RM", "Heaviest", "Volume", "Reps", "Time"),
            bg record-subtle, text record, radius pill, font xs
  row       record name (base), value (numeric), date (sm, text-muted), tap opens the workout
  states    new (badge pulses once on appear, haptic record), past
  used on   S06, S15, S17, S19
```

```
Toast
  variants  record ("New record: Bench Press 1RM 105 kg"), info ("Workout saved"), undo ("Set deleted · Undo")
  states    appear from the top, auto-dismiss after 3 s, swipe up to dismiss
  tokens    bg surface, shadow pop, radius lg, padding sm md, icon record / accent
  a11y      posted as an accessibility announcement; undo stays 6 s with VoiceOver on
  used on   S06, S02
```

```
ConfirmDialog
  what      system .confirmationDialog / .alert
  uses      Discard workout? · Delete routine? · Delete workout? (records will be recalculated) ·
            Update "Push Day" with today's changes? (Update routine / Keep original) ·
            A workout is already running (Resume / Discard and start new)
  rule      the destructive button is role .destructive, Cancel is always present
  used on   many
```

```
EmptyState
  content   SF Symbol (44pt, text-muted), title (lg), one-line body (sm, text-muted), primary action
  copy      written fresh, e.g. S02 "No routines yet" / "Save the workouts you repeat and start them in one tap." /
            "Create routine"; S16 "Nothing logged yet" / "Finished workouts show up here." / "Start a workout"
  used on   S02, S04, S06, S16, S19, S20, S21
```

```
Form fields
  text      bg surface-2, radius md, height 44, font base, placeholder text-muted, focus border accent 2pt,
            error border danger + message (xs, danger) below
  number    same, font numeric, trailing unit label (sm, text-muted)
  toggle    system Toggle, tint accent
  segmented system Picker(.segmented)
  date-time system DatePicker(.compact)
  a11y      every field has a visible label or an accessibilityLabel; errors are announced
  used on   S01, S03, S05, S12, S13, S14, S21, S22, S23
```

```
NavBar
  what      system NavigationStack; large title on root tabs (display), inline title in pushed screens
  trailing  S06: Finish (primary sm); S03: Save; S16: gear (Settings)
  used on   all
```

## Primitives to build first

These go in `App/DesignSystem/`, together with a `DesignGallery` screen that
shows every component in every state in both themes. Only the Debug build can
reach it (long-press the app version in Settings). It is the first thing
`/replica-build` compiles, before any feature screen:

`PrimaryButtonStyle`, `SecondaryButtonStyle`, `TintedButtonStyle`, `GhostButtonStyle`,
`DestructiveButtonStyle`, `Card`, `StatTile`, `SetTypeChip`, `SetRow` (all 8 exercise types),
`SetCheckbox`, `FilterChip`, `RecordBadge`, `Toast`, `EmptyState`, `RestTimerOverlay`,
`NumberField`, `SectionHeader`.

An HTML preview of the same tokens and components is in [gallery.html](gallery.html), to judge
the palette and density on Windows before any Swift is compiled.

---

## Ranked module

```
StatusHeader
  height    52 pt, above every tab
  content   avatar 34 pt (accent ring) + "Lv.N" (rounded heavy 13) over an XPBar 64 × 6; global RankBadge 22 + rank label;
            streak (flame in streak colour, count); calculator button
  states    unranked (badge "–", label muted), streak 0 (flame at 35 %)
  tokens    bg bg, bottom hairline border
  a11y      avatar button "Profile" with value "Level N, x of y XP"; streak read as "Streak: N days"
  used on   root
```

```
RankPill
  what      sub-tab of the Ranks screen (Your Rank, Bodygraph, Calculator)
  states    selected (bg accent, text on-accent), unselected (bg surface-2, 1 pt border), pressed
  tokens    capsule, height chip-height + 4, font sm/600, padding md
  a11y      button with .isSelected
  used on   Ranks, design gallery; FilterChip uses the same look
```

```
RankBanner
  content   RankBadge 84, "GOLD III · 87 LP" (rounded heavy, uppercase), global strength rating
  states    ranked (tier gradient, 2 pt tier border), unranked (surface, border)
  tokens    tier palette (RankTier.palette), radius lg
  a11y      one combined element
  used on   Ranks › Your Rank
```

```
RankBadge
  what      original six-sided badge, tier gradient fill, tier border, inner ring, division numeral (★ for Olympian, – unranked)
  sizes     22 (header), 24–36 (rows), 52 (calculator), 84 (banner)
  a11y      label = rank title or "Unranked"
  used on   header, ranks, exercise detail, celebration, muscle list
```

```
TierCard (.tierCard(color))
  what      stat card with a 2 pt border in the global tier's colour ("Muscles ranked 9/16", "Best lift")
  tokens    bg surface, radius lg, padding card-padding
  used on   Ranks › Your Rank (Rank standings)
```

```
GSRChart
  content   title "GSR over time", period menu (1M, 3M, 6M, 1Y, All), area + line + points in accent,
            y axis labelled with divisions (G3, P1…) in tier colours, dashed grid in border colour
  states    empty period ("No ranked workout in this period.")
  a11y      chart labelled "Global strength rating over time"
  used on   Ranks › Your Rank
```

```
RankedBodygraph
  what      original front/back silhouettes (neutral grey body) with 16 muscle zones filled in their tier colour, unranked = unranked role
  states    selected muscle (white 2 pt outline), unranked
  a11y      one element: "Body graph: N of 16 muscles ranked"; the list below gives each muscle
  used on   Ranks › Bodygraph, design gallery
```

```
MuscleGroupRow
  content   hexagon icon, group name, "2/3 ranked" or the group's tier in its border colour, chevron
  states    collapsed, expanded (muscle rows with badge and rank), complete (tier gradient at 55 % behind the header)
  a11y      button with hint "Shows/Hides the muscles"; muscle rows combined
  used on   Ranks › Bodygraph
```

```
XPBar
  what      capsule track surface-2, fill accent; 6 pt in the header, 8 pt on the celebration (animates on appear)
  used on   header, Home quests card, celebration
```

```
QuestsCard
  content   streak (flame, count, "days streak"), level + XPBar + "x / y XP", today's 3 quests, this week's 3 quests
  states    quest done (check in success, title struck through), not done (circle, x/y)
  used on   Home
```

```
ExerciseMediaFrame
  sizes     48 (pickers, radius 10), 36 (logger, radius 8, tap = preview sheet), full width 16:10 (detail, 200–220 pt)
  states    picture on light card (#F1F5F9) with 1 pt border, transparent picture on a dark gradient,
            no picture (mini muscle figure in accent + equipment icon)
  a11y      hidden (the exercise name is next to it)
  used on   exercise picker, exercise list, live workout, exercise detail, preview sheet
```
