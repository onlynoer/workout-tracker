"use server";
// Server actions: everything in the app that WRITES to the database.
import { pbkdf2Sync, randomBytes } from "node:crypto";
import { redirect } from "next/navigation";
import { clearQueryLog, query, transaction } from "@/lib/db";

const errMsg = (e: unknown) => (e instanceof Error ? e.message : String(e));
const str = (fd: FormData, key: string) => String(fd.get(key) ?? "").trim();
const numOrNull = (v: string) => (v === "" ? null : Number(v));

// Same format as etl/seed_app_data.py: pbkdf2_sha256$iterations$salt$hash
function hashPassword(pw: string) {
  const salt = randomBytes(16);
  const digest = pbkdf2Sync(pw, salt, 120_000, 32, "sha256");
  return `pbkdf2_sha256$120000$${salt.toString("hex")}$${digest.toString("hex")}`;
}

/** Sign up: INSERT a new row into users. */
export async function signUp(fd: FormData) {
  const username = str(fd, "username");
  const email = str(fd, "email");
  const password = str(fd, "password");
  let dest: string;
  try {
    if (!username || !email || !password) throw new Error("All fields are required.");
    await query(
      "Sign up: insert user",
      `
      INSERT INTO users (username, email, password_hash)
      VALUES ($1, $2, $3)
      RETURNING user_id, username, email, created_at
      `,
      [username, email, hashPassword(password)],
    );
    dest = `/users/${encodeURIComponent(username)}?created=user`;
  } catch (e) {
    dest = `/signup?error=${encodeURIComponent(errMsg(e))}`;
  }
  redirect(dest);
}

/** Create a plan with one workout day and up to 3 exercises (4 tables, one transaction). */
export async function createPlan(fd: FormData) {
  const username = str(fd, "username");
  const back = `/users/${encodeURIComponent(username)}`;
  let dest: string;
  try {
    const exercises = [1, 2, 3]
      .map((i) => ({
        name: str(fd, `ex${i}`),
        sets: Number(str(fd, `sets${i}`) || 3),
        reps: Number(str(fd, `reps${i}`) || 10),
        weight: numOrNull(str(fd, `weight${i}`)),
      }))
      .filter((x) => x.name);
    if (!str(fd, "plan_name") || !str(fd, "workout_name") || exercises.length === 0)
      throw new Error("Give the plan a name, a day name, and at least one exercise.");

    await transaction(async (q) => {
      // Only one active plan at a time: retire the old one (history is kept).
      await q(
        "Retire previous active plan",
        `
        UPDATE workout_plans SET is_active = FALSE
        WHERE is_active AND user_id = (SELECT user_id FROM users WHERE username = $1)
        `,
        [username],
      );
      const plan = await q(
        "Create plan",
        `
        INSERT INTO workout_plans (user_id, plan_name, description)
        SELECT user_id, $2, $3 FROM users WHERE username = $1
        RETURNING plan_id, plan_name, is_active, created_at
        `,
        [username, str(fd, "plan_name"), str(fd, "description") || null],
      );
      if (plan.rowCount === 0) throw new Error(`No user named ${username}`);
      const day = await q(
        "Create workout day",
        `
        INSERT INTO plan_workouts (plan_id, workout_name, workout_order)
        VALUES ($1, $2, 1)
        RETURNING plan_workout_id, workout_name
        `,
        [plan.rows[0].plan_id, str(fd, "workout_name")],
      );
      for (const [i, x] of exercises.entries()) {
        const res = await q(
          `Add exercise ${i + 1} to the day`,
          `
          INSERT INTO plan_exercises
              (plan_workout_id, exercise_id, exercise_order, target_sets, target_reps, target_weight_lbs)
          SELECT $1, exercise_id, $2, $3, $4, $5
          FROM exercises WHERE lower(exercise_name) = lower($6)
          RETURNING plan_exercise_id, exercise_id, target_sets, target_reps, target_weight_lbs
          `,
          [day.rows[0].plan_workout_id, i + 1, x.sets, x.reps, x.weight, x.name],
        );
        if (res.rowCount === 0) throw new Error(`No exercise named "${x.name}" in the library`);
      }
    });
    dest = `${back}?created=plan`;
  } catch (e) {
    dest = `${back}?error=${encodeURIComponent(errMsg(e))}`;
  }
  redirect(dest);
}

/** Log a workout: one workout_sessions row, a session_exercises row per exercise, an exercise_sets row per set. */
export async function logWorkout(fd: FormData) {
  const planWorkoutId = Number(str(fd, "plan_workout_id"));
  const planExerciseIds = fd.getAll("plan_exercise_id").map(Number);
  let dest: string;
  try {
    const sessionId = await transaction(async (q) => {
      const session = await q(
        "Log session",
        `
        INSERT INTO workout_sessions (plan_workout_id, duration_mins, session_notes)
        VALUES ($1, $2, $3)
        RETURNING session_id, session_date
        `,
        [planWorkoutId, numOrNull(str(fd, "duration_mins")), str(fd, "session_notes") || null],
      );
      const sessionId = session.rows[0].session_id as number;

      for (const peId of planExerciseIds) {
        const sets = fd
          .getAll(`reps_${peId}`)
          .map((r, i) => ({ reps: String(r).trim(), weight: String(fd.getAll(`weight_${peId}`)[i] ?? "").trim() }))
          .filter((s) => s.reps !== "");
        if (sets.length === 0) continue; // exercise skipped
        const se = await q(
          "Log exercise performed",
          `
          INSERT INTO session_exercises (session_id, plan_exercise_id)
          VALUES ($1, $2)
          RETURNING session_exercise_id
          `,
          [sessionId, peId],
        );
        for (const [n, s] of sets.entries()) {
          await q(
            "Log set",
            `
            INSERT INTO exercise_sets (session_exercise_id, set_number, repetitions, weight_lbs)
            VALUES ($1, $2, $3, $4)
            RETURNING set_id
            `,
            [se.rows[0].session_exercise_id, n + 1, Number(s.reps), Number(s.weight || 0)],
          );
        }
      }
      return sessionId;
    });
    dest = `/sessions/${sessionId}?created=1`;
  } catch (e) {
    dest = `/log?workout=${planWorkoutId}&user=${encodeURIComponent(str(fd, "username"))}&error=${encodeURIComponent(errMsg(e))}`;
  }
  redirect(dest);
}

/** Delete a logged session. ON DELETE CASCADE removes its session_exercises and exercise_sets. */
export async function deleteSession(fd: FormData) {
  const res = await query(
    "Delete session",
    `
    DELETE FROM workout_sessions ws
    USING plan_workouts pw, workout_plans wp, users u
    WHERE ws.session_id = $1
      AND pw.plan_workout_id = ws.plan_workout_id
      AND wp.plan_id = pw.plan_id
      AND u.user_id = wp.user_id
    RETURNING ws.session_id, u.username
    `,
    [Number(str(fd, "session_id"))],
  );
  const username = res.rows[0]?.username as string | undefined;
  redirect(username ? `/users/${encodeURIComponent(username)}?deleted=1` : "/");
}

export async function clearLog() {
  clearQueryLog();
  redirect("/queries");
}
