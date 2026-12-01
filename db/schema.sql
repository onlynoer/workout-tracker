-- =====================================================================
-- Fitness & Workout Tracker -- PostgreSQL schema
-- Run against an empty database:
--   psql -U fitness -d fitness_tracker -f db/schema.sql
-- Safe to re-run: drops and recreates every table.
-- =====================================================================

BEGIN;

DROP TABLE IF EXISTS exercise_sets     CASCADE;
DROP TABLE IF EXISTS session_exercises CASCADE;
DROP TABLE IF EXISTS workout_sessions  CASCADE;
DROP TABLE IF EXISTS plan_exercises    CASCADE;
DROP TABLE IF EXISTS plan_workouts     CASCADE;
DROP TABLE IF EXISTS workout_plans     CASCADE;
DROP TABLE IF EXISTS exercise_equipment CASCADE;
DROP TABLE IF EXISTS exercise_muscles  CASCADE;
DROP TABLE IF EXISTS exercises         CASCADE;
DROP TABLE IF EXISTS equipment         CASCADE;
DROP TABLE IF EXISTS muscles           CASCADE;
DROP TABLE IF EXISTS muscle_groups     CASCADE;
DROP TABLE IF EXISTS data_sources      CASCADE;
DROP TABLE IF EXISTS users             CASCADE;


-- ---------------------------------------------------------------------
-- users  (UML: User)  -- "user" is a reserved word in PostgreSQL
-- ---------------------------------------------------------------------
CREATE TABLE users (
    user_id        UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    username       VARCHAR(50)  NOT NULL,
    email          VARCHAR(255) NOT NULL,
    password_hash  VARCHAR(255) NOT NULL,          -- never store plain-text passwords
    created_at     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT uq_users_username UNIQUE (username),
    CONSTRAINT uq_users_email    UNIQUE (email),
    CONSTRAINT ck_users_email    CHECK (email LIKE '%_@_%.__%')
);

-- =====================================================================
-- Exercise library -- loaded from the outside data source (wger)
-- =====================================================================

-- ---------------------------------------------------------------------
-- data_sources  -- the outside data source(s) that exercises came from.
-- Facts about the source (URL, maintainer, license) live here once,
-- instead of being repeated on every exercise row (3NF).
-- ---------------------------------------------------------------------
CREATE TABLE data_sources (
    source_id      SERIAL       PRIMARY KEY,
    source_name    VARCHAR(100) NOT NULL,
    source_url     VARCHAR(255) NOT NULL,
    maintainer     VARCHAR(100) NOT NULL,
    license        VARCHAR(150) NOT NULL,
    retrieved_at   TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT uq_data_sources_name UNIQUE (source_name)
);

-- ---------------------------------------------------------------------
-- muscle_groups  (UML: MuscleGroups) -- wger's exercise categories
-- (Arms, Legs, Abs, Chest, Back, Shoulders, Calves, Cardio)
-- ---------------------------------------------------------------------
CREATE TABLE muscle_groups (
    muscle_group_id SERIAL       PRIMARY KEY,
    group_name      VARCHAR(50)  NOT NULL,       -- UML had INT; it is text
    body_region     VARCHAR(20)  NOT NULL,
    description     VARCHAR(255),
    CONSTRAINT uq_muscle_groups_name UNIQUE (group_name),
    CONSTRAINT ck_muscle_groups_region
        CHECK (body_region IN ('upper', 'lower', 'core', 'full body'))
);

-- ---------------------------------------------------------------------
-- muscles -- individual muscles (wger: 16, e.g. "Biceps brachii")
-- ---------------------------------------------------------------------
CREATE TABLE muscles (
    muscle_id     SERIAL       PRIMARY KEY,
    muscle_name   VARCHAR(80)  NOT NULL,          -- anatomical name
    common_name   VARCHAR(50),                    -- e.g. "Biceps"; NULL if the source has none
    is_front      BOOLEAN      NOT NULL,          -- front or back of the body
    CONSTRAINT uq_muscles_name UNIQUE (muscle_name)
);

-- ---------------------------------------------------------------------
-- equipment -- e.g. Barbell, Dumbbell, Pull-up bar
-- ---------------------------------------------------------------------
CREATE TABLE equipment (
    equipment_id    SERIAL      PRIMARY KEY,
    equipment_name  VARCHAR(50) NOT NULL,
    CONSTRAINT uq_equipment_name UNIQUE (equipment_name)
);

-- ---------------------------------------------------------------------
-- exercises  (UML: Exercise)
-- Rows with source_id/external_id came from an outside source;
-- rows with both NULL were created inside the app.
-- ---------------------------------------------------------------------
CREATE TABLE exercises (
    exercise_id      SERIAL       PRIMARY KEY,
    muscle_group_id  INT          NOT NULL
        REFERENCES muscle_groups (muscle_group_id) ON DELETE RESTRICT,
    exercise_name    VARCHAR(150) NOT NULL,
    description      TEXT,
    source_id        INT
        REFERENCES data_sources (source_id) ON DELETE RESTRICT,
    external_id      VARCHAR(64),                 -- wger exercise UUID
    source_author    VARCHAR(255),                -- who contributed this exercise (attribution)
    license          VARCHAR(30),                 -- per-exercise license, e.g. 'CC-BY-SA 4'
    CONSTRAINT uq_exercises_source_external UNIQUE (source_id, external_id),
    CONSTRAINT ck_exercises_source_pair
        CHECK ((source_id IS NULL) = (external_id IS NULL))
);
-- exercise names are unique regardless of capitalization ("Plank" = "plank")
CREATE UNIQUE INDEX uq_exercises_name_ci ON exercises (lower(exercise_name));
CREATE INDEX ix_exercises_muscle_group ON exercises (muscle_group_id);

-- ---------------------------------------------------------------------
-- exercise_muscles -- many-to-many: muscles worked by an exercise
-- ---------------------------------------------------------------------
CREATE TABLE exercise_muscles (
    exercise_id  INT     NOT NULL REFERENCES exercises (exercise_id) ON DELETE CASCADE,
    muscle_id    INT     NOT NULL REFERENCES muscles (muscle_id)     ON DELETE RESTRICT,
    is_primary   BOOLEAN NOT NULL,              -- primary mover vs. secondary/assisting
    PRIMARY KEY (exercise_id, muscle_id)
);
CREATE INDEX ix_exercise_muscles_muscle ON exercise_muscles (muscle_id);

-- ---------------------------------------------------------------------
-- exercise_equipment -- many-to-many: equipment an exercise needs
-- ---------------------------------------------------------------------
CREATE TABLE exercise_equipment (
    exercise_id   INT NOT NULL REFERENCES exercises (exercise_id) ON DELETE CASCADE,
    equipment_id  INT NOT NULL REFERENCES equipment (equipment_id) ON DELETE RESTRICT,
    PRIMARY KEY (exercise_id, equipment_id)
);
CREATE INDEX ix_exercise_equipment_equipment ON exercise_equipment (equipment_id);

-- =====================================================================
-- App data -- created by users of the tracker
-- =====================================================================

-- ---------------------------------------------------------------------
-- workout_plans  (UML: WorkoutPlans)
-- ---------------------------------------------------------------------
CREATE TABLE workout_plans (
    plan_id      SERIAL       PRIMARY KEY,
    user_id      UUID         NOT NULL
        REFERENCES users (user_id) ON DELETE CASCADE,
    plan_name    VARCHAR(100) NOT NULL,
    description  VARCHAR(500),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now(),
    is_active    BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_workout_plans_user_name UNIQUE (user_id, plan_name)
);

-- ---------------------------------------------------------------------
-- plan_workouts  (UML: PlanWorkouts) -- a day in a plan, e.g. "Push Day"
-- Composition: deleting a plan deletes its workouts.
-- ---------------------------------------------------------------------
CREATE TABLE plan_workouts (
    plan_workout_id  SERIAL       PRIMARY KEY,     -- UML: workout_plan_id
    plan_id          INT          NOT NULL
        REFERENCES workout_plans (plan_id) ON DELETE CASCADE,
    workout_name     VARCHAR(100) NOT NULL,
    workout_order    SMALLINT     NOT NULL,
    CONSTRAINT uq_plan_workouts_order UNIQUE (plan_id, workout_order),
    CONSTRAINT uq_plan_workouts_name  UNIQUE (plan_id, workout_name),
    CONSTRAINT ck_plan_workouts_order CHECK (workout_order > 0)
);

-- ---------------------------------------------------------------------
-- plan_exercises  (UML: PlanExercise) -- an exercise prescribed in a workout
-- ---------------------------------------------------------------------
CREATE TABLE plan_exercises (
    plan_exercise_id   SERIAL        PRIMARY KEY,
    plan_workout_id    INT           NOT NULL
        REFERENCES plan_workouts (plan_workout_id) ON DELETE CASCADE,
    exercise_id        INT           NOT NULL
        REFERENCES exercises (exercise_id) ON DELETE RESTRICT,
    exercise_order     SMALLINT      NOT NULL,
    target_sets        SMALLINT      NOT NULL,
    target_reps        SMALLINT      NOT NULL,
    target_weight_lbs  NUMERIC(6,2),                 -- NULL = bodyweight
    CONSTRAINT uq_plan_exercises_order    UNIQUE (plan_workout_id, exercise_order),
    CONSTRAINT uq_plan_exercises_exercise UNIQUE (plan_workout_id, exercise_id),
    CONSTRAINT ck_plan_exercises_order  CHECK (exercise_order > 0),
    CONSTRAINT ck_plan_exercises_sets   CHECK (target_sets BETWEEN 1 AND 20),
    CONSTRAINT ck_plan_exercises_reps   CHECK (target_reps BETWEEN 1 AND 100),
    CONSTRAINT ck_plan_exercises_weight CHECK (target_weight_lbs >= 0)
);
CREATE INDEX ix_plan_exercises_exercise ON plan_exercises (exercise_id);

-- ---------------------------------------------------------------------
-- workout_sessions  (UML: WorkoutSession) -- one time the user did a workout
-- RESTRICT: workout history can't be deleted by editing a plan;
-- retire old plans with workout_plans.is_active = FALSE instead.
-- ---------------------------------------------------------------------
CREATE TABLE workout_sessions (
    session_id       SERIAL       PRIMARY KEY,
    plan_workout_id  INT          NOT NULL
        REFERENCES plan_workouts (plan_workout_id) ON DELETE RESTRICT,
    session_date     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    duration_mins    SMALLINT,
    session_notes    VARCHAR(500),
    CONSTRAINT uq_workout_sessions_workout_date UNIQUE (plan_workout_id, session_date),
    CONSTRAINT ck_workout_sessions_duration CHECK (duration_mins BETWEEN 1 AND 600)
);
CREATE INDEX ix_workout_sessions_date ON workout_sessions (session_date);

-- ---------------------------------------------------------------------
-- session_exercises  (UML: SessionExercise) -- a planned exercise performed in a session
-- ---------------------------------------------------------------------
CREATE TABLE session_exercises (
    session_exercise_id  SERIAL       PRIMARY KEY,
    session_id           INT          NOT NULL
        REFERENCES workout_sessions (session_id) ON DELETE CASCADE,
    plan_exercise_id     INT          NOT NULL
        REFERENCES plan_exercises (plan_exercise_id) ON DELETE RESTRICT,
    notes                VARCHAR(500),
    CONSTRAINT uq_session_exercises UNIQUE (session_id, plan_exercise_id)
);
CREATE INDEX ix_session_exercises_plan_exercise ON session_exercises (plan_exercise_id);

-- ---------------------------------------------------------------------
-- exercise_sets  (UML: ExerciseSets) -- each set actually lifted
-- ---------------------------------------------------------------------
CREATE TABLE exercise_sets (
    set_id               SERIAL        PRIMARY KEY,
    session_exercise_id  INT           NOT NULL
        REFERENCES session_exercises (session_exercise_id) ON DELETE CASCADE,
    set_number           SMALLINT      NOT NULL,
    repetitions          SMALLINT      NOT NULL,
    weight_lbs           NUMERIC(6,2)  NOT NULL DEFAULT 0,   -- 0 = bodyweight
    CONSTRAINT uq_exercise_sets_number UNIQUE (session_exercise_id, set_number),
    CONSTRAINT ck_exercise_sets_number CHECK (set_number > 0),
    CONSTRAINT ck_exercise_sets_reps   CHECK (repetitions BETWEEN 0 AND 200),
    CONSTRAINT ck_exercise_sets_weight CHECK (weight_lbs >= 0)
);

COMMIT;
