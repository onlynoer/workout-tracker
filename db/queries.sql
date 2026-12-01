-- =====================================================================
-- Fitness & Workout Tracker -- queries
-- Each query is what a screen/endpoint in the app would run.
-- Demo values (e.g. username 'alex_lifts') stand in for parameters; in the
-- Python/FastAPI layer they become %(username)s placeholders.
-- Time windows are measured from the user's latest session, so results
-- don't go empty as the calendar moves past the demo data.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 0. Row counts per table (proof of 500+ rows)
-- ---------------------------------------------------------------------
SELECT 'users' AS table_name, count(*) AS row_count FROM users
UNION ALL SELECT 'data_sources',       count(*) FROM data_sources
UNION ALL SELECT 'muscle_groups',      count(*) FROM muscle_groups
UNION ALL SELECT 'muscles',            count(*) FROM muscles
UNION ALL SELECT 'equipment',          count(*) FROM equipment
UNION ALL SELECT 'exercises',          count(*) FROM exercises
UNION ALL SELECT 'exercise_muscles',   count(*) FROM exercise_muscles
UNION ALL SELECT 'exercise_equipment', count(*) FROM exercise_equipment
UNION ALL SELECT 'workout_plans',      count(*) FROM workout_plans
UNION ALL SELECT 'plan_workouts',      count(*) FROM plan_workouts
UNION ALL SELECT 'plan_exercises',     count(*) FROM plan_exercises
UNION ALL SELECT 'workout_sessions',   count(*) FROM workout_sessions
UNION ALL SELECT 'session_exercises',  count(*) FROM session_exercises
UNION ALL SELECT 'exercise_sets',      count(*) FROM exercise_sets
ORDER BY row_count DESC;


-- =====================================================================
-- PART A -- Exercise library (outside data source: wger)
-- =====================================================================

-- A1. Where the library came from: exercises loaded per license
SELECT ds.source_name, ds.source_url, ds.retrieved_at::date AS retrieved,
       e.license, count(*) AS exercises
FROM data_sources ds
JOIN exercises e ON e.source_id = ds.source_id
GROUP BY ds.source_id, e.license
ORDER BY exercises DESC;

-- A2. Library breakdown by muscle group, with how complete the source data is
SELECT mg.body_region, mg.group_name,
       count(*) AS exercises,
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM exercise_equipment ee
                                      WHERE ee.exercise_id = e.exercise_id)) AS with_equipment_listed,
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM exercise_muscles em
                                      WHERE em.exercise_id = e.exercise_id)) AS with_muscles_listed
FROM muscle_groups mg
JOIN exercises e ON e.muscle_group_id = mg.muscle_group_id
GROUP BY mg.muscle_group_id
ORDER BY mg.body_region, exercises DESC;

-- A3. "Add exercise" picker: Chest exercises doable with only dumbbells and/or a bench
--     (relational division: every piece of equipment the exercise needs is in the list)
SELECT e.exercise_id, e.exercise_name,
       string_agg(q.equipment_name, ', ' ORDER BY q.equipment_name) AS equipment
FROM exercises e
JOIN muscle_groups mg      ON mg.muscle_group_id = e.muscle_group_id
JOIN exercise_equipment ee ON ee.exercise_id = e.exercise_id
JOIN equipment q           ON q.equipment_id = ee.equipment_id
WHERE mg.group_name = 'Chest'
GROUP BY e.exercise_id
HAVING bool_and(q.equipment_name IN ('Dumbbell', 'Bench', 'Incline bench'))
ORDER BY e.exercise_name;

-- A4. Exercise detail page: every muscle an exercise works, primary first
SELECT e.exercise_name, mg.group_name,
       m.muscle_name, m.common_name,
       CASE WHEN em.is_primary THEN 'primary' ELSE 'secondary' END AS role,
       e.source_author AS contributed_by, e.license
FROM exercises e
JOIN muscle_groups mg     ON mg.muscle_group_id = e.muscle_group_id
JOIN exercise_muscles em  ON em.exercise_id = e.exercise_id
JOIN muscles m            ON m.muscle_id = em.muscle_id
WHERE e.exercise_name = 'Bench Press'
ORDER BY em.is_primary DESC, m.muscle_name;

-- A5. Find exercises by muscle: everything that trains the hamstrings as a primary mover,
--     with the other muscles it also works
SELECT e.exercise_name,
       string_agg(DISTINCT coalesce(m2.common_name, m2.muscle_name), ', ')
           FILTER (WHERE m2.muscle_id <> m.muscle_id) AS also_works
FROM muscles m
JOIN exercise_muscles em       ON em.muscle_id = m.muscle_id AND em.is_primary
JOIN exercises e               ON e.exercise_id = em.exercise_id
LEFT JOIN exercise_muscles em2 ON em2.exercise_id = e.exercise_id
LEFT JOIN muscles m2           ON m2.muscle_id = em2.muscle_id
WHERE m.common_name = 'Hamstrings'
GROUP BY e.exercise_id
ORDER BY e.exercise_name;

-- A6. Most-used equipment across the library
SELECT q.equipment_name, count(*) AS exercises
FROM equipment q
JOIN exercise_equipment ee ON ee.equipment_id = q.equipment_id
GROUP BY q.equipment_id
ORDER BY exercises DESC;

-- A7. Suggestions: most popular library exercises in users' plans for a muscle group
SELECT e.exercise_name,
       count(DISTINCT wp.user_id) AS users_with_it_in_a_plan
FROM exercises e
JOIN muscle_groups mg  ON mg.muscle_group_id = e.muscle_group_id
JOIN plan_exercises pe ON pe.exercise_id = e.exercise_id
JOIN plan_workouts pw  ON pw.plan_workout_id = pe.plan_workout_id
JOIN workout_plans wp  ON wp.plan_id = pw.plan_id
WHERE mg.group_name = 'Legs'
GROUP BY e.exercise_id
ORDER BY users_with_it_in_a_plan DESC, e.exercise_name
LIMIT 5;


-- =====================================================================
-- PART B -- Plans
-- =====================================================================

-- B1. A user's plans with size and how often each was used
SELECT wp.plan_name, wp.is_active, wp.created_at::date AS created,
       count(DISTINCT pw.plan_workout_id)  AS workouts,
       count(DISTINCT pe.plan_exercise_id) AS exercises,
       count(DISTINCT ws.session_id)       AS sessions_logged
FROM users u
JOIN workout_plans wp      ON wp.user_id = u.user_id
JOIN plan_workouts pw      ON pw.plan_id = wp.plan_id
LEFT JOIN plan_exercises pe   ON pe.plan_workout_id = pw.plan_workout_id
LEFT JOIN workout_sessions ws ON ws.plan_workout_id = pw.plan_workout_id
WHERE u.username = 'alex_lifts'
GROUP BY wp.plan_id
ORDER BY wp.is_active DESC, wp.created_at DESC;

-- B2. Full layout of the user's active plan (day -> exercises in order)
SELECT pw.workout_order, pw.workout_name,
       pe.exercise_order, e.exercise_name, mg.group_name AS muscle_group,
       pe.target_sets || ' x ' || pe.target_reps                     AS sets_x_reps,
       coalesce(pe.target_weight_lbs::text || ' lbs', 'bodyweight')  AS target_weight
FROM users u
JOIN workout_plans wp  ON wp.user_id = u.user_id AND wp.is_active
JOIN plan_workouts pw  ON pw.plan_id = wp.plan_id
JOIN plan_exercises pe ON pe.plan_workout_id = pw.plan_workout_id
JOIN exercises e       ON e.exercise_id = pe.exercise_id
JOIN muscle_groups mg  ON mg.muscle_group_id = e.muscle_group_id
WHERE u.username = 'alex_lifts'
ORDER BY pw.workout_order, pe.exercise_order;

-- B3. Muscle-group coverage of each active plan (are any groups neglected?)
SELECT u.username, wp.plan_name,
       string_agg(DISTINCT mg.group_name, ', ' ORDER BY mg.group_name) AS muscle_groups_trained,
       count(DISTINCT mg.muscle_group_id)                               AS groups_covered
FROM users u
JOIN workout_plans wp  ON wp.user_id = u.user_id AND wp.is_active
JOIN plan_workouts pw  ON pw.plan_id = wp.plan_id
JOIN plan_exercises pe ON pe.plan_workout_id = pw.plan_workout_id
JOIN exercises e       ON e.exercise_id = pe.exercise_id
JOIN muscle_groups mg  ON mg.muscle_group_id = e.muscle_group_id
GROUP BY u.username, wp.plan_name
ORDER BY groups_covered DESC;


-- B4. Muscles the user's active plan never trains as a primary mover (anti-join)
SELECT m.muscle_name, m.common_name,
       CASE WHEN m.is_front THEN 'front' ELSE 'back' END AS side
FROM muscles m
WHERE NOT EXISTS (
    SELECT 1
    FROM users u
    JOIN workout_plans wp    ON wp.user_id = u.user_id AND wp.is_active
    JOIN plan_workouts pw    ON pw.plan_id = wp.plan_id
    JOIN plan_exercises pe   ON pe.plan_workout_id = pw.plan_workout_id
    JOIN exercise_muscles em ON em.exercise_id = pe.exercise_id AND em.is_primary
    WHERE u.username = 'maria.g' AND em.muscle_id = m.muscle_id
)
ORDER BY m.muscle_name;


-- =====================================================================
-- PART C -- Workout history and progress
-- =====================================================================

-- C1. Recent workout history for a user
SELECT ws.session_date::date AS date, wp.plan_name, pw.workout_name, ws.duration_mins,
       count(es.set_id)                       AS total_sets,
       sum(es.repetitions)                    AS total_reps,
       sum(es.repetitions * es.weight_lbs)    AS volume_lbs,
       ws.session_notes
FROM users u
JOIN workout_plans wp     ON wp.user_id = u.user_id
JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id
JOIN workout_sessions ws  ON ws.plan_workout_id = pw.plan_workout_id
JOIN session_exercises se ON se.session_id = ws.session_id
JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
WHERE u.username = 'alex_lifts'
GROUP BY ws.session_id, wp.plan_name, pw.workout_name
ORDER BY ws.session_date DESC
LIMIT 10;

-- C2. Compare the latest session of a workout with the previous one
--     (the "compare with last time" screen)
WITH per_exercise AS (
    SELECT ws.session_id, ws.session_date, e.exercise_name, pe.exercise_order,
           max(es.weight_lbs)                 AS top_weight,
           sum(es.repetitions)                AS total_reps,
           sum(es.repetitions * es.weight_lbs) AS volume,
           dense_rank() OVER (ORDER BY ws.session_date DESC) AS recency   -- 1 = latest
    FROM users u
    JOIN workout_plans wp     ON wp.user_id = u.user_id AND wp.is_active
    JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id AND pw.workout_name = 'Push Day'
    JOIN workout_sessions ws  ON ws.plan_workout_id = pw.plan_workout_id
    JOIN session_exercises se ON se.session_id = ws.session_id
    JOIN plan_exercises pe    ON pe.plan_exercise_id = se.plan_exercise_id
    JOIN exercises e          ON e.exercise_id = pe.exercise_id
    JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
    WHERE u.username = 'alex_lifts'
    GROUP BY ws.session_id, e.exercise_name, pe.exercise_order
)
SELECT cur.exercise_name,
       prev.session_date::date AS previous_date, prev.top_weight AS prev_top_lbs, prev.total_reps AS prev_reps,
       cur.session_date::date  AS latest_date,   cur.top_weight  AS latest_top_lbs, cur.total_reps AS latest_reps,
       cur.top_weight - prev.top_weight AS weight_change,
       cur.volume - prev.volume         AS volume_change
FROM per_exercise cur
LEFT JOIN per_exercise prev ON prev.exercise_name = cur.exercise_name AND prev.recency = 2
WHERE cur.recency = 1
ORDER BY cur.exercise_order;

-- C3. Personal records: heaviest set and best estimated 1-rep max per exercise
--     Epley formula: 1RM = weight * (1 + reps / 30)
SELECT DISTINCT ON (e.exercise_name)
       e.exercise_name,
       es.weight_lbs, es.repetitions,
       round(es.weight_lbs * (1 + es.repetitions / 30.0), 1) AS est_1rm_lbs,
       ws.session_date::date AS achieved_on
FROM users u
JOIN workout_plans wp     ON wp.user_id = u.user_id
JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id
JOIN workout_sessions ws  ON ws.plan_workout_id = pw.plan_workout_id
JOIN session_exercises se ON se.session_id = ws.session_id
JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
JOIN plan_exercises pe    ON pe.plan_exercise_id = se.plan_exercise_id
JOIN exercises e          ON e.exercise_id = pe.exercise_id
WHERE u.username = 'alex_lifts' AND es.weight_lbs > 0
ORDER BY e.exercise_name, est_1rm_lbs DESC, ws.session_date;

-- C4. Weekly progress chart for one exercise (best estimated 1RM per week)
WITH weekly AS (
SELECT date_trunc('week', ws.session_date)::date                    AS week_of,
       max(es.weight_lbs)                                           AS top_weight_lbs,
       round(max(es.weight_lbs * (1 + es.repetitions / 30.0)), 1)   AS best_est_1rm
FROM users u
JOIN workout_plans wp     ON wp.user_id = u.user_id
JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id
JOIN workout_sessions ws  ON ws.plan_workout_id = pw.plan_workout_id
JOIN session_exercises se ON se.session_id = ws.session_id
JOIN plan_exercises pe    ON pe.plan_exercise_id = se.plan_exercise_id
JOIN exercises e          ON e.exercise_id = pe.exercise_id
JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
WHERE u.username = 'alex_lifts' AND e.exercise_name = 'Barbell Full Squat'
GROUP BY week_of
)
SELECT week_of, top_weight_lbs, best_est_1rm,
       best_est_1rm - lag(best_est_1rm) OVER (ORDER BY week_of) AS change_vs_prev_week
FROM weekly
ORDER BY week_of;

-- C5. Weekly training volume per muscle group, last 4 weeks of the user's training
WITH user_sets AS (
    SELECT ws.session_date, mg.group_name, es.repetitions, es.weight_lbs
    FROM users u
    JOIN workout_plans wp     ON wp.user_id = u.user_id
    JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id
    JOIN workout_sessions ws  ON ws.plan_workout_id = pw.plan_workout_id
    JOIN session_exercises se ON se.session_id = ws.session_id
    JOIN plan_exercises pe    ON pe.plan_exercise_id = se.plan_exercise_id
    JOIN exercises e          ON e.exercise_id = pe.exercise_id
    JOIN muscle_groups mg     ON mg.muscle_group_id = e.muscle_group_id
    JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
    WHERE u.username = 'priya_strong'
)
SELECT date_trunc('week', session_date)::date AS week_of, group_name,
       count(*)                     AS sets,
       sum(repetitions * weight_lbs) AS volume_lbs
FROM user_sets
WHERE session_date > (SELECT max(session_date) FROM user_sets) - interval '4 weeks'
GROUP BY week_of, group_name
ORDER BY week_of, sets DESC;

-- C6. Plan adherence: target vs. what was actually done (last 30 days of training)
WITH recent AS (
    SELECT pe.plan_exercise_id, se.session_exercise_id
    FROM users u
    JOIN workout_plans wp     ON wp.user_id = u.user_id AND wp.is_active
    JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id
    JOIN plan_exercises pe    ON pe.plan_workout_id = pw.plan_workout_id
    JOIN session_exercises se ON se.plan_exercise_id = pe.plan_exercise_id
    JOIN workout_sessions ws  ON ws.session_id = se.session_id
    WHERE u.username = 'alex_lifts'
      AND ws.session_date > (SELECT max(ws2.session_date)
                             FROM workout_sessions ws2
                             JOIN plan_workouts pw2 ON pw2.plan_workout_id = ws2.plan_workout_id
                             WHERE pw2.plan_id = wp.plan_id) - interval '30 days'
)
SELECT pw.workout_name, e.exercise_name,
       pe.target_sets, pe.target_reps,
       round(avg(s.sets_done), 1)                               AS avg_sets_done,
       round(avg(s.avg_reps), 1)                                AS avg_reps_per_set,
       round(100.0 * avg((s.sets_done >= pe.target_sets
                          AND s.min_reps >= pe.target_reps)::int), 0) AS pct_sessions_target_hit
FROM recent r
JOIN plan_exercises pe ON pe.plan_exercise_id = r.plan_exercise_id
JOIN plan_workouts pw  ON pw.plan_workout_id = pe.plan_workout_id
JOIN exercises e       ON e.exercise_id = pe.exercise_id
JOIN LATERAL (
    SELECT count(*) AS sets_done, avg(es.repetitions) AS avg_reps, min(es.repetitions) AS min_reps
    FROM exercise_sets es WHERE es.session_exercise_id = r.session_exercise_id
) s ON TRUE
GROUP BY pw.workout_order, pw.workout_name, pe.exercise_order, e.exercise_name, pe.target_sets, pe.target_reps
ORDER BY pw.workout_order, pe.exercise_order;

-- C7. Consistency across all users: sessions per week and days since last workout
SELECT u.username,
       count(ws.session_id)                                       AS total_sessions,
       round(count(ws.session_id)
             / greatest(1, (max(ws.session_date)::date - min(ws.session_date)::date) / 7.0), 1)
                                                                  AS sessions_per_week,
       (SELECT max(session_date) FROM workout_sessions)::date
         - max(ws.session_date)::date                             AS days_since_last
FROM users u
LEFT JOIN workout_plans wp    ON wp.user_id = u.user_id
LEFT JOIN plan_workouts pw    ON pw.plan_id = wp.plan_id
LEFT JOIN workout_sessions ws ON ws.plan_workout_id = pw.plan_workout_id
GROUP BY u.user_id
ORDER BY sessions_per_week DESC NULLS LAST;


-- =====================================================================
-- PART D -- Data going IN (what the app runs when a user does things)
-- Wrapped in a transaction that ROLLS BACK so the demo can be re-run
-- without changing the dataset. Change ROLLBACK to COMMIT to keep it.
-- =====================================================================
BEGIN;

-- D1. Sign up
INSERT INTO users (username, email, password_hash)
VALUES ('demo_user', 'demo_user@example.com', 'pbkdf2_sha256$120000$<salt>$<hash>');

-- D2. Create a plan with one workout and two exercises from the library
INSERT INTO workout_plans (user_id, plan_name, description)
SELECT user_id, 'Starter Plan', 'Created during the demo' FROM users WHERE username = 'demo_user';

INSERT INTO plan_workouts (plan_id, workout_name, workout_order)
SELECT wp.plan_id, 'Day 1', 1
FROM workout_plans wp JOIN users u USING (user_id)
WHERE u.username = 'demo_user' AND wp.plan_name = 'Starter Plan';

INSERT INTO plan_exercises (plan_workout_id, exercise_id, exercise_order, target_sets, target_reps, target_weight_lbs)
SELECT pw.plan_workout_id, e.exercise_id, v.ord, v.sets, v.reps, v.weight
FROM (VALUES (1, 'Barbell Full Squat', 3, 8, 95.0),
             (2, 'Push-Ups',           3, 12, NULL)) AS v(ord, name, sets, reps, weight)
JOIN exercises e ON e.exercise_name = v.name
CROSS JOIN plan_workouts pw
JOIN workout_plans wp ON wp.plan_id = pw.plan_id
JOIN users u ON u.user_id = wp.user_id
WHERE u.username = 'demo_user' AND pw.workout_name = 'Day 1';

-- D3. Log a session: the session, each exercise performed, and each set
INSERT INTO workout_sessions (plan_workout_id, session_date, duration_mins, session_notes)
SELECT pw.plan_workout_id, now(), 35, 'First workout!'
FROM plan_workouts pw JOIN workout_plans wp USING (plan_id) JOIN users u USING (user_id)
WHERE u.username = 'demo_user';

INSERT INTO session_exercises (session_id, plan_exercise_id)
SELECT ws.session_id, pe.plan_exercise_id
FROM workout_sessions ws
JOIN plan_exercises pe ON pe.plan_workout_id = ws.plan_workout_id
JOIN plan_workouts pw  ON pw.plan_workout_id = ws.plan_workout_id
JOIN workout_plans wp  ON wp.plan_id = pw.plan_id
JOIN users u           ON u.user_id = wp.user_id
WHERE u.username = 'demo_user';

INSERT INTO exercise_sets (session_exercise_id, set_number, repetitions, weight_lbs)
SELECT se.session_exercise_id, s.n,
       CASE WHEN e.exercise_name = 'Push-Ups' THEN 12 - s.n ELSE 8 END,
       coalesce(pe.target_weight_lbs, 0)
FROM session_exercises se
JOIN plan_exercises pe ON pe.plan_exercise_id = se.plan_exercise_id
JOIN exercises e       ON e.exercise_id = pe.exercise_id
JOIN workout_sessions ws ON ws.session_id = se.session_id
JOIN plan_workouts pw  ON pw.plan_workout_id = ws.plan_workout_id
JOIN workout_plans wp  ON wp.plan_id = pw.plan_id
JOIN users u           ON u.user_id = wp.user_id
CROSS JOIN generate_series(1, 3) AS s(n)
WHERE u.username = 'demo_user';

-- D4. Show what was just logged
SELECT e.exercise_name, es.set_number, es.repetitions, es.weight_lbs
FROM users u
JOIN workout_plans wp     ON wp.user_id = u.user_id
JOIN plan_workouts pw     ON pw.plan_id = wp.plan_id
JOIN workout_sessions ws  ON ws.plan_workout_id = pw.plan_workout_id
JOIN session_exercises se ON se.session_id = ws.session_id
JOIN plan_exercises pe    ON pe.plan_exercise_id = se.plan_exercise_id
JOIN exercises e          ON e.exercise_id = pe.exercise_id
JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
WHERE u.username = 'demo_user'
ORDER BY pe.exercise_order, es.set_number;

-- D5. Constraints at work: each of these would be rejected
--   duplicate username  -> uq_users_username
--   INSERT INTO users (username, email, password_hash) VALUES ('alex_lifts', 'x@example.com', 'x');
--   negative weight     -> ck_exercise_sets_weight
--   UPDATE exercise_sets SET weight_lbs = -5 WHERE set_id = 1;
--   deleting a workout that has history -> FK RESTRICT on workout_sessions
--   DELETE FROM plan_workouts WHERE plan_workout_id = 1;

-- D6. Retire a plan instead of deleting it (keeps history)
UPDATE workout_plans SET is_active = FALSE
WHERE plan_name = 'Starter Plan'
  AND user_id = (SELECT user_id FROM users WHERE username = 'demo_user');

ROLLBACK;
