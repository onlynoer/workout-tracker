# Fitness & Workout Tracker: Database Overview

**DBMS:** PostgreSQL 16 (Docker). **Software layer:** Python 3 with psycopg 3. All loading goes
through Python scripts, and the FastAPI/Next.js UI will use the same queries.
**Outside data source:** [wger](https://wger.de), an open-source workout manager with a public,
Creative Commons-licensed exercise database.

## Schema (14 tables, all in 3NF)

| Table | Purpose | Key / uniqueness constraints |
|---|---|---|
| `data_sources` | The outside source (name, URL, maintainer, license) | PK; UNIQUE `source_name` |
| `muscle_groups` | wger's 8 categories (Arms, Legs, Chest…) | PK; UNIQUE `group_name` |
| `muscles` | 16 individual muscles (anatomical + common name) | PK; UNIQUE `muscle_name` |
| `equipment` | 12 equipment types | PK; UNIQUE `equipment_name` |
| `exercises` | Exercise library, with per-exercise author and license | PK; UNIQUE (`source_id`, `external_id`); UNIQUE `lower(exercise_name)` |
| `exercise_muscles` | M:N exercise ↔ muscle, flagged primary/secondary | composite PK (`exercise_id`, `muscle_id`) |
| `exercise_equipment` | M:N exercise ↔ equipment | composite PK (`exercise_id`, `equipment_id`) |
| `users` | Accounts (hashed passwords) | PK UUID; UNIQUE `username`, UNIQUE `email` |
| `workout_plans` | A user's plan; `is_active` retires old plans | PK; UNIQUE (`user_id`, `plan_name`) |
| `plan_workouts` | Days within a plan (e.g. "Push Day") | PK; UNIQUE (`plan_id`, `workout_order`), (`plan_id`, `workout_name`) |
| `plan_exercises` | Exercises per day, with target sets/reps/weight | PK; UNIQUE (`plan_workout_id`, `exercise_order`) |
| `workout_sessions` | Each time a user performs a workout | PK; UNIQUE (`plan_workout_id`, `session_date`) |
| `session_exercises` | A planned exercise as performed in a session | PK; UNIQUE (`session_id`, `plan_exercise_id`) |
| `exercise_sets` | Every set logged: reps and weight | PK; UNIQUE (`session_exercise_id`, `set_number`) |

Every surrogate (SERIAL/UUID) key also has a UNIQUE constraint on the table's natural key.
Foreign keys follow the UML relationships. Composition relationships use `ON DELETE CASCADE`.
Workout history is protected with `ON DELETE RESTRICT`, so editing a plan can't erase past
sessions. CHECK constraints reject impossible values: negative weight, zero sets, and an external
ID without a source.

**Normalization.** wger lists several muscles and pieces of equipment per exercise. I stored those
in junction tables, not lists, to keep the schema in 1NF and 3NF. Facts about the source live once
in `data_sources`, so they aren't repeated on every exercise. Derived values (volume, estimated
1RM, totals) are computed in queries, never stored.

## Data (~12,000 rows)

- **Outside source (wger):** `load_exercises.py` reads a snapshot of wger's official data
  (`data/wger/`, from github.com/wger-project/wger). With `--api` it pulls the same data live from
  the wger REST API instead. The cleaning steps:
  - keep only the English translation of each exercise
  - strip HTML from descriptions
  - rename wger's 25 duplicate exercise names so each one is unique (e.g. "Barbell squat" vs "Barbell Squat")
  - store a muscle listed as both primary and secondary only once, as primary

  Upserts make the load re-runnable without duplicates. Result: 8 muscle groups, 16 muscles,
  12 equipment types, 872 exercises, 1,614 exercise–muscle links and 625 exercise–equipment links.
- **System-generated data:** `seed_app_data.py` simulates 12 users on 5 plan templates built from
  wger exercises. Users train 3–5×/week for up to 16 weeks with progressive overload, plus some
  skipped exercises, missed reps and notes. Some users have a retired earlier plan, and one has a
  new account with no history yet. The generator is seeded, so the data is reproducible. Result:
  17 plans, 55 workouts, 243 planned exercises, ~470 sessions, ~2,000 session exercises, ~6,400 sets.

## Queries (`db/queries.sql`)

- **Exercise library (wger):** exercises per license; how complete the source data is per group;
  an equipment-filtered picker (relational division with `HAVING bool_and`); an exercise's
  primary/secondary muscles; search by muscle; equipment usage; popular-exercise suggestions.
- **Plans:** a user's plans with usage counts, the full active-plan layout, muscle-group coverage,
  and muscles a plan never trains (anti-join with `NOT EXISTS`).
- **Progress:** recent history with volume; latest vs. previous session of the same workout (window
  functions); personal records with estimated 1RM (`DISTINCT ON`); weekly 1RM trend with `LAG`;
  weekly volume per muscle group; target-vs-actual adherence (`LATERAL` join); consistency across all users.
- **Data in:** sign-up, plan creation, and logging a full session (session → exercises → sets), all run
  in a rolled-back transaction, plus examples of constraint violations the schema rejects.

## Deliverables

`db/dumps/fitness_tracker_schema.sql` (schema-only pg_dump) and `db/dumps/fitness_tracker_data.sql`
(data-only pg_dump, `--inserts`). The README has the commands to rebuild and restore.
