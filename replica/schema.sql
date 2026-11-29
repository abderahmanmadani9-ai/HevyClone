-- Schema v1 for the Hevy-style workout tracker (personal, local-first iOS app).
-- Dialect: SQLite, run by GRDB as migration "v1". Run with PRAGMA foreign_keys = ON
-- (GRDB turns it on by default).
--
-- Conventions
--   ids          TEXT uuid (lowercase). Seeded exercises use a stable slug id instead
--                (e.g. 'bench_press_barbell') so app updates can refresh them.
--   times        TEXT in UTC, 'YYYY-MM-DD HH:MM:SS.SSS' (GRDB's own Date format). Sorts correctly as text.
--                Local dates (body measurements) are TEXT 'YYYY-MM-DD' in the device time zone.
--   units        weight in kg, distance in metres, duration in seconds, always.
--                kg/lbs, km/mi, cm/in are display settings only.
--   owner        none: one user, one device, one database file. If iCloud sync or a server is
--                added later, add user_id to every table and an authorisation check per query.
--   access rule  data-layer only: all reads and writes go through the Repository types; no
--                view writes SQL directly.

-- foreign keys are enabled by GRDB on every connection

-- ---------------------------------------------------------------------------
-- Settings: a single row (id = 1).
-- ---------------------------------------------------------------------------
create table settings (
  id                        integer primary key check (id = 1),
  weight_unit               text not null default 'kg'  check (weight_unit in ('kg','lbs')),
  distance_unit             text not null default 'km'  check (distance_unit in ('km','mi')),
  measurement_unit          text not null default 'cm'  check (measurement_unit in ('cm','in')),
  first_day_of_week         integer not null default 2  check (first_day_of_week between 1 and 7), -- 1 = Sunday (Calendar.weekday)
  theme                     text not null default 'system' check (theme in ('system','light','dark')),
  default_rest_seconds      integer          check (default_rest_seconds is null or default_rest_seconds between 5 and 900), -- null = off
  previous_values_source    text not null default 'any' check (previous_values_source in ('any','same_routine')),
  rpe_enabled               integer not null default 0 check (rpe_enabled in (0,1)),
  plate_calculator_enabled  integer not null default 1 check (plate_calculator_enabled in (0,1)),
  warmup_calculator_enabled integer not null default 1 check (warmup_calculator_enabled in (0,1)),
  warmup_formula            text not null default '[{"percent":40,"reps":10},{"percent":60,"reps":5},{"percent":80,"reps":3}]',
  plate_rounding_kg         real not null default 2.5 check (plate_rounding_kg > 0),
  dumbbell_rounding_kg      real not null default 2.0 check (dumbbell_rounding_kg > 0),
  bar_weight_kg             real not null default 20  check (bar_weight_kg >= 0),
  available_plates_kg       text not null default '[25,20,15,10,5,2.5,1.25]', -- json array, per side
  include_warmups_in_stats  integer not null default 0 check (include_warmups_in_stats in (0,1)),
  keep_awake                integer not null default 1 check (keep_awake in (0,1)),
  smart_superset_scroll     integer not null default 1 check (smart_superset_scroll in (0,1)),
  inline_timer              integer not null default 1 check (inline_timer in (0,1)),
  live_pr_enabled           integer not null default 1 check (live_pr_enabled in (0,1)),
  sound_volume              text not null default 'normal' check (sound_volume in ('off','low','normal','high')),
  onboarded_at              text,
  updated_at                text not null default (strftime('%Y-%m-%d %H:%M:%f','now'))
);
insert into settings (id, default_rest_seconds) values (1, 90);

-- ---------------------------------------------------------------------------
-- Exercise library (seeded + custom).
-- ---------------------------------------------------------------------------
create table exercise_template (
  id                   text primary key,
  title                text not null check (length(trim(title)) > 0),
  type                 text not null check (type in (
                         'weight_reps','reps_only','bodyweight_reps','bodyweight_assisted_reps',
                         'duration','weight_duration','distance_duration','short_distance_weight')),
  primary_muscle       text not null check (primary_muscle in (
                         'abdominals','shoulders','biceps','triceps','forearms','quadriceps','hamstrings',
                         'calves','glutes','abductors','adductors','lats','upper_back','traps','lower_back',
                         'chest','cardio','neck','full_body','other')),
  equipment            text not null check (equipment in (
                         'none','barbell','dumbbell','kettlebell','machine','plate','resistance_band',
                         'suspension','other')),
  is_custom            integer not null default 0 check (is_custom in (0,1)),
  instructions         text,            -- our own short cues; never Hevy's text
  image_path           text,            -- custom exercises only, file in Application Support
  pinned_note          text,            -- shown wherever this exercise is added
  weight_unit_override text check (weight_unit_override in ('kg','lbs')), -- per-exercise unit, null = settings
  rest_seconds         integer check (rest_seconds is null or rest_seconds between 0 and 900),
                                        -- last rest chosen by hand; 0 = off; null = use settings default
  archived_at          text,            -- custom exercises that have history are archived, not deleted
  search_key           text not null,   -- lowercased, diacritics folded title, for search
  created_at           text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  updated_at           text not null default (strftime('%Y-%m-%d %H:%M:%f','now'))
);
create index exercise_template_search    on exercise_template (search_key);
create index exercise_template_muscle    on exercise_template (primary_muscle);
create index exercise_template_equipment on exercise_template (equipment);
create unique index exercise_template_custom_title
  on exercise_template (lower(title)) where is_custom = 1 and archived_at is null;

create table exercise_secondary_muscle (
  exercise_template_id text not null references exercise_template(id) on delete cascade,
  muscle               text not null check (muscle in (
                         'abdominals','shoulders','biceps','triceps','forearms','quadriceps','hamstrings',
                         'calves','glutes','abductors','adductors','lats','upper_back','traps','lower_back',
                         'chest','cardio','neck','full_body','other')),
  primary key (exercise_template_id, muscle)
);
create index exercise_secondary_muscle_by_muscle on exercise_secondary_muscle (muscle);

-- ---------------------------------------------------------------------------
-- Routines.
-- ---------------------------------------------------------------------------
create table routine_folder (
  id         text primary key,
  title      text not null check (length(trim(title)) > 0),
  position   integer not null default 0,
  created_at text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  updated_at text not null default (strftime('%Y-%m-%d %H:%M:%f','now'))
);
create index routine_folder_position on routine_folder (position);

create table routine (
  id         text primary key,
  folder_id  text references routine_folder(id) on delete set null, -- deleting a folder keeps its routines
  title      text not null check (length(trim(title)) > 0),
  notes      text,
  position   integer not null default 0,
  created_at text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  updated_at text not null default (strftime('%Y-%m-%d %H:%M:%f','now'))
);
create index routine_folder_id on routine (folder_id, position);

create table routine_exercise (
  id                   text primary key,
  routine_id           text not null references routine(id) on delete cascade,
  exercise_template_id text not null references exercise_template(id) on delete restrict,
  position             integer not null,
  superset_group       integer,         -- exercises sharing a number form one superset
  rest_seconds         integer check (rest_seconds is null or rest_seconds between 0 and 900), -- 0 = off
  notes                text
);
create index routine_exercise_routine  on routine_exercise (routine_id, position);
create index routine_exercise_template on routine_exercise (exercise_template_id);

create table routine_set (
  id                  text primary key,
  routine_exercise_id text not null references routine_exercise(id) on delete cascade,
  position            integer not null,
  type                text not null default 'normal' check (type in ('normal','warmup','dropset','failure')),
  weight_kg           real check (weight_kg is null or weight_kg >= -500),  -- negative = assisted
  reps                integer check (reps is null or reps >= 0),
  rep_range_low       integer check (rep_range_low is null or rep_range_low >= 0),
  rep_range_high      integer,
  distance_m          real check (distance_m is null or distance_m >= 0),
  duration_s          integer check (duration_s is null or duration_s >= 0),
  check (rep_range_high is null or (rep_range_low is not null and rep_range_high >= rep_range_low))
);
create index routine_set_exercise on routine_set (routine_exercise_id, position);

-- ---------------------------------------------------------------------------
-- Workouts (one in progress at most; finished ones are history).
-- ---------------------------------------------------------------------------
create table workout (
  id                   text primary key,
  routine_id           text references routine(id) on delete set null, -- history outlives the routine
  title                text not null default '',
  description          text,
  start_time           text not null,
  end_time             text,                         -- null while in progress
  is_in_progress       integer not null default 1 check (is_in_progress in (0,1)),
  paused_at            text,                         -- stopwatch paused
  paused_seconds       integer not null default 0,   -- total paused time, subtracted from duration
  rest_ends_at         text,                         -- running rest timer, survives app kill
  rest_exercise_id     text,                         -- workout_exercise.id the timer belongs to
  created_at           text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  updated_at           text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  check (is_in_progress = 1 or end_time is not null),
  check (end_time is null or end_time >= start_time)
);
-- The hard constraint: at most one workout in progress.
create unique index workout_one_in_progress on workout (is_in_progress) where is_in_progress = 1;
create index workout_history  on workout (is_in_progress, start_time desc);
create index workout_routine  on workout (routine_id, start_time desc);

create table workout_exercise (
  id                   text primary key,
  workout_id           text not null references workout(id) on delete cascade,
  exercise_template_id text not null references exercise_template(id) on delete restrict,
  position             integer not null,
  superset_group       integer,
  rest_seconds         integer check (rest_seconds is null or rest_seconds between 0 and 900),
  notes                text
);
create index workout_exercise_workout  on workout_exercise (workout_id, position);
create index workout_exercise_template on workout_exercise (exercise_template_id, workout_id);

create table workout_set (
  id                  text primary key,
  workout_exercise_id text not null references workout_exercise(id) on delete cascade,
  position            integer not null,
  type                text not null default 'normal' check (type in ('normal','warmup','dropset','failure')),
  weight_kg           real check (weight_kg is null or weight_kg >= -500),
  reps                integer check (reps is null or reps >= 0),
  distance_m          real check (distance_m is null or distance_m >= 0),
  duration_s          integer check (duration_s is null or duration_s >= 0),
  rpe                 real check (rpe is null or (rpe between 6 and 10 and rpe * 2 = cast(rpe * 2 as integer))),
  completed           integer not null default 0 check (completed in (0,1)),
  completed_at        text
);
create index workout_set_exercise on workout_set (workout_exercise_id, position);

create table workout_media (
  id         text primary key,
  workout_id text not null references workout(id) on delete cascade,
  position   integer not null check (position between 0 and 2),  -- max 3 per workout
  file_path  text not null,                                       -- Application Support, deleted with the row
  created_at text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  unique (workout_id, position)
);

-- ---------------------------------------------------------------------------
-- Personal records: one row each time a record was broken.
-- Current best = max(value) per (exercise_template_id, kind, reps).
-- Rebuilt for an exercise whenever a finished workout containing it is edited or deleted.
-- ---------------------------------------------------------------------------
create table personal_record (
  id                   text primary key,
  exercise_template_id text not null references exercise_template(id) on delete cascade,
  kind                 text not null check (kind in (
                         'best_1rm','heaviest_weight','best_set_volume','best_session_volume',
                         'most_reps','most_session_reps','longest_duration','longest_distance','rep_max')),
  reps                 integer not null default 0,  -- only for rep_max (heaviest weight at N reps); 0 otherwise
  value                real not null,               -- kg, reps, seconds or metres depending on kind
  workout_id           text not null references workout(id) on delete cascade,
  workout_set_id       text references workout_set(id) on delete cascade, -- null for session kinds
  achieved_at          text not null
);
create index personal_record_best on personal_record (exercise_template_id, kind, reps, value desc);
create index personal_record_set  on personal_record (workout_set_id);
create index personal_record_workout on personal_record (workout_id);

-- ---------------------------------------------------------------------------
-- Body measurements: one entry per local date.
-- ---------------------------------------------------------------------------
create table body_measurement (
  date             text primary key check (date glob '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  weight_kg        real check (weight_kg is null or weight_kg > 0),
  lean_mass_kg     real,
  fat_percent      real check (fat_percent is null or fat_percent between 0 and 100),
  neck_cm real, shoulder_cm real, chest_cm real,
  left_bicep_cm real, right_bicep_cm real, left_forearm_cm real, right_forearm_cm real,
  abdomen_cm real, waist_cm real, hips_cm real,
  left_thigh_cm real, right_thigh_cm real, left_calf_cm real, right_calf_cm real,
  picture_path     text,
  created_at       text not null default (strftime('%Y-%m-%d %H:%M:%f','now')),
  updated_at       text not null default (strftime('%Y-%m-%d %H:%M:%f','now'))
);
