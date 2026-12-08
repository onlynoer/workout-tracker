# Fitness & Workout Tracker: Database Setup

PostgreSQL (in Docker) and Python 3 (psycopg 3). The outside data source is
[wger](https://wger.de), an open-source workout manager with a public, Creative Commons-licensed
exercise database (872 English exercises, 16 muscles, 12 equipment types, 8 categories).

```
docker-compose.yml        Postgres 16 container (db: fitness_tracker, user/pass: fitness/fitness)

requirements.txt          Python dependency (psycopg 3)

data/wger/                snapshot of wger's exercise data (official fixtures from github.com/wger-project/wger; commit in SNAPSHOT_COMMIT.txt)

db/schema.sql             hand-written DDL (tables, keys, constraints)

db/queries.sql            the app's queries: reads, progress reports, and inserts

db/dumps/                 pg_dump output for submission (schema-only + data-only)

etl/load_exercises.py     loads wger -> data_sources, muscle_groups, muscles, equipment, exercises, exercise_muscles, exercise_equipment

etl/seed_app_data.py      generates users, plans, sessions and sets (the app's own data)

OVERVIEW.md               one-page overview for the assignment
```

## 1. Start Postgres

```bash
docker compose up -d
```

If you already have a Postgres container, skip this and set `DATABASE_URL` to point at it.
Also change the container name `fitness-db` in the commands below to yours.
If port 5432 is already in use on your machine, change `"5432:5432"` to `"5433:5432"` and use port 5433 below.

## 2. Create the tables and load data

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate      macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt

# create tables (re-runnable: drops and recreates). You can also open schema.sql in SQLTools and run it.
docker cp db/schema.sql fitness-db:/tmp/schema.sql
docker exec fitness-db psql -U fitness -d fitness_tracker -v ON_ERROR_STOP=1 -f /tmp/schema.sql

# load the outside data source, then generate app data
python etl/load_exercises.py          # from the wger snapshot in data/wger/
#   or: python etl/load_exercises.py --api   (pulls live from https://wger.de/api/v2)
python etl/seed_app_data.py
```

`load_exercises.py` reads the snapshot by default, so the load is repeatable and works offline.
`--api` reads the same data live from wger's REST API (`exercisecategory`, `muscle`, `equipment`,
`exerciseinfo`, following its paginated `next` links). Either way, the data is cleaned the same way
before loading:
- keeps only the English translation of each exercise
- strips HTML from descriptions
- renames duplicate exercise names so each one is unique
- stores a muscle listed as both primary and secondary only once, as primary

The scripts connect to `postgresql://fitness:fitness@localhost:5432/fitness_tracker` by default.
To use another database, set `DATABASE_URL`. For example, in PowerShell:
`$env:DATABASE_URL="postgresql://user:pass@localhost:5432/dbname"`.

## 3. Run the queries (SQLTools in VS Code)

Add a SQLTools connection: PostgreSQL driver, server `localhost`, port `5432`,
database `fitness_tracker`, username `fitness`, password `fitness`.
Open `db/queries.sql`. Put the cursor in a query and run **Run on active connection**
(Ctrl+E Ctrl+E), or select a block and run the selection.
Part D runs inside `BEGIN ... ROLLBACK`, so run that whole block at once. It won't change your data.

## 4. Export the dumps

Run pg_dump inside the container, then copy the files out. This works the same on
Windows, macOS and Linux. Redirecting with `>` in PowerShell writes UTF-16, which breaks the files.

```bash
docker exec fitness-db pg_dump -U fitness -d fitness_tracker --schema-only --no-owner --no-privileges -f /tmp/fitness_tracker_schema.sql

docker exec fitness-db pg_dump -U fitness -d fitness_tracker --data-only --inserts --no-owner --no-privileges -f /tmp/fitness_tracker_data.sql

docker cp fitness-db:/tmp/fitness_tracker_schema.sql db/dumps/

docker cp fitness-db:/tmp/fitness_tracker_data.sql db/dumps/
```

`--inserts` writes plain `INSERT` statements instead of `COPY ... FROM stdin`. That makes the data file readable, and it can run in SQLTools as well as in psql.

**Restore the dumps into an empty database:**
```bash
docker exec fitness-db createdb -U fitness fitness_restore

docker cp db/dumps/fitness_tracker_schema.sql fitness-db:/tmp/

docker cp db/dumps/fitness_tracker_data.sql fitness-db:/tmp/

docker exec fitness-db psql -U fitness -d fitness_restore -f /tmp/fitness_tracker_schema.sql

docker exec fitness-db psql -U fitness -d fitness_restore -f /tmp/fitness_tracker_data.sql
```

## 5. Run the web UI (Next.js + Tailwind)

Needs Node.js 20+ and the database from steps 1–2.

```bash
cd frontend
npm install
npm run dev        # http://localhost:3000
```

It connects to `postgresql://fitness:fitness@localhost:5432/fitness_tracker` (override with `DATABASE_URL`).

| Page | What it does |
|------|--------------|
| Dashboard | Rows per table, and every user with session stats |
| Exercises | Search the wger library; detail page shows muscles, equipment, who uses it |
| User page | Plans, active plan layout, recent workouts, personal records, **create a plan** |
| Sign up | **INSERT** into `users` (PBKDF2 password hash) |
| Log workout | **INSERT** into `workout_sessions`, `session_exercises`, `exercise_sets` in one transaction |
| Session page | The sets just logged; **DELETE** the session (cascades) |
| SQL console | Run your own read-only query to check what changed |
| Query log | Every statement the app sent, with parameters, row counts and timing |

Every result panel has a **Show SQL** toggle. Postgres also logs every statement
(`log_statement=all` in docker-compose.yml): `docker logs -f fitness-db`.

## Changes from the original UML

| UML | Database | Why |
|---|---|---|
| `User` | `users`, `password` -> `password_hash` | `user` is reserved in PostgreSQL. Passwords are stored only as hashes. |
| `Exercise.external_source` | new `data_sources` table, plus `exercises.source_id` FK | The source's URL, maintainer and license are stored once, not repeated on all 872 rows. |
| `Exercise.source_author` | kept on `exercises` | In wger, each exercise has its own contributor. That's an attribute of the exercise, and CC-BY-SA requires the attribution. |
| (new) | `exercises.license` | wger licenses each exercise separately (CC-BY-SA 3, CC-BY-SA 4 or CC0). |
| `MuscleGroups` | `muscle_groups` = wger's 8 categories (Arms, Legs, Chest…); `group_name` is text, not INT | Matches the UML's one-to-many link: each exercise belongs to one group. |
| (new) | `muscles` + `exercise_muscles` (primary/secondary) | An exercise works several muscles. That is many-to-many, which needs a junction table to stay in 1NF/3NF. |
| (new) | `equipment` + `exercise_equipment` | An exercise can need several pieces of equipment. Same reason. |
| `PlanWorkouts.workout_plan_id` | `plan_workout_id` (FKs renamed to match) | The old name was easy to confuse with `plan_id` / WorkoutPlans. |
| `DOUBLE` weights | `NUMERIC(6,2)` | Exact decimals (e.g. 152.50), with no float rounding. |

**Delete rules:** deleting a plan deletes its workouts and planned exercises, and deleting a
session deletes its exercises and sets (the composition diamonds in the UML). A workout or
planned exercise that already has logged sessions can't be deleted (`RESTRICT`), so history is
never lost by editing a plan. Set `workout_plans.is_active = FALSE` to retire a plan instead.
To delete a user account, the app has to delete that user's sessions first, in the same transaction.

## Data attribution

Exercise data © the wger contributors (each exercise's author is in `exercises.source_author`), licensed
CC-BY-SA 3.0/4.0 or CC0 as recorded in `exercises.license`. Source: https://wger.de and
https://github.com/wger-project/wger.
