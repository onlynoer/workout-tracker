import Link from "next/link";
import { notFound } from "next/navigation";
import { connection } from "next/server";
import { createPlan } from "@/app/actions";
import { Banner, Card, Page, QueryCard, buttonClass, inputClass } from "@/components/ui";
import { query } from "@/lib/db";

type Props = {
  params: Promise<{ username: string }>;
  searchParams: Promise<{ created?: string; deleted?: string; error?: string }>;
};

export default function UserPage(props: Props) {
  return (
    <Page title="User profile">
      <UserContent {...props} />
    </Page>
  );
}

async function UserContent({ params, searchParams }: Props) {
  await connection();
  const username = decodeURIComponent((await params).username);
  const sp = await searchParams;

  const user = await query(
    "User account",
    `
    SELECT user_id, username, email, created_at
    FROM users
    WHERE username = $1
    `,
    [username],
  );
  if (user.rowCount === 0) notFound();

  const plans = await query(
    "Plans",
    `
    SELECT wp.plan_name, wp.is_active, wp.created_at::date AS created,
           count(DISTINCT pw.plan_workout_id)  AS workouts,
           count(DISTINCT pe.plan_exercise_id) AS exercises,
           count(DISTINCT ws.session_id)       AS sessions_logged
    FROM users u
    JOIN workout_plans wp         ON wp.user_id = u.user_id
    LEFT JOIN plan_workouts pw    ON pw.plan_id = wp.plan_id
    LEFT JOIN plan_exercises pe   ON pe.plan_workout_id = pw.plan_workout_id
    LEFT JOIN workout_sessions ws ON ws.plan_workout_id = pw.plan_workout_id
    WHERE u.username = $1
    GROUP BY wp.plan_id
    ORDER BY wp.is_active DESC, wp.created_at DESC
    `,
    [username],
  );

  const layout = await query(
    "Active plan layout",
    `
    SELECT pw.workout_order AS day, pw.workout_name,
           pe.exercise_order AS "#", e.exercise_name, mg.group_name AS muscle_group,
           pe.target_sets || ' x ' || pe.target_reps                     AS sets_x_reps,
           coalesce(pe.target_weight_lbs::text || ' lbs', 'bodyweight')  AS target_weight
    FROM users u
    JOIN workout_plans wp  ON wp.user_id = u.user_id AND wp.is_active
    JOIN plan_workouts pw  ON pw.plan_id = wp.plan_id
    JOIN plan_exercises pe ON pe.plan_workout_id = pw.plan_workout_id
    JOIN exercises e       ON e.exercise_id = pe.exercise_id
    JOIN muscle_groups mg  ON mg.muscle_group_id = e.muscle_group_id
    WHERE u.username = $1
    ORDER BY pw.workout_order, pe.exercise_order
    `,
    [username],
  );

  const history = await query(
    "Recent workouts",
    `
    SELECT ws.session_id, ws.session_date, wp.plan_name, pw.workout_name, ws.duration_mins,
           count(es.set_id)                    AS total_sets,
           sum(es.repetitions)                 AS total_reps,
           sum(es.repetitions * es.weight_lbs) AS volume_lbs,
           ws.session_notes
    FROM users u
    JOIN workout_plans wp          ON wp.user_id = u.user_id
    JOIN plan_workouts pw          ON pw.plan_id = wp.plan_id
    JOIN workout_sessions ws       ON ws.plan_workout_id = pw.plan_workout_id
    LEFT JOIN session_exercises se ON se.session_id = ws.session_id
    LEFT JOIN exercise_sets es     ON es.session_exercise_id = se.session_exercise_id
    WHERE u.username = $1
    GROUP BY ws.session_id, wp.plan_name, pw.workout_name
    ORDER BY ws.session_date DESC
    LIMIT 10
    `,
    [username],
  );

  const prs = await query(
    "Personal records (best estimated 1-rep max)",
    `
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
    WHERE u.username = $1 AND es.weight_lbs > 0
    ORDER BY e.exercise_name, est_1rm_lbs DESC, ws.session_date
    `,
    [username],
  );

  const exerciseNames = await query(
    "Exercise names for the plan form",
    `SELECT exercise_name FROM exercises ORDER BY exercise_name`,
  );

  return (
    <>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 className="text-xl font-semibold">@{username}</h2>
        <Link href={`/log?user=${encodeURIComponent(username)}`} className={buttonClass}>
          Log a workout
        </Link>
      </div>

      {sp.created === "user" && <Banner kind="ok">Account created. The new row in <code>users</code> is shown below.</Banner>}
      {sp.created === "plan" && <Banner kind="ok">Plan created (rows inserted into workout_plans, plan_workouts and plan_exercises).</Banner>}
      {sp.deleted && <Banner kind="ok">Session deleted. Its exercises and sets were removed by ON DELETE CASCADE.</Banner>}
      {sp.error && <Banner kind="error">{sp.error}</Banner>}

      <QueryCard result={user} />
      <QueryCard result={plans} description="Every plan this user has made, with how many sessions were logged against it." />
      <QueryCard result={layout} description="Each day of the active plan and the exercises in it, in order." />
      <QueryCard
        result={history}
        description="Last 10 sessions with totals summed from exercise_sets. Click a session_id to see its sets."
        links={[{ column: "session_id", href: (r) => `/sessions/${r.session_id}` }]}
      />
      <QueryCard result={prs} description="Epley formula: 1RM = weight × (1 + reps / 30). DISTINCT ON keeps the best set per exercise." />

      <Card title="Create a new plan">
        <p className="mb-3 text-sm text-zinc-500">
          Inserts into workout_plans, plan_workouts and plan_exercises in one transaction. The current active plan is retired (is_active = false), not deleted.
        </p>
        <form action={createPlan} className="flex flex-col gap-3">
          <input type="hidden" name="username" value={username} />
          <div className="flex flex-wrap gap-3">
            <input name="plan_name" placeholder="Plan name, e.g. Starter Plan" required className={inputClass} />
            <input name="workout_name" placeholder="Day name, e.g. Day 1" required className={inputClass} />
            <input name="description" placeholder="Description (optional)" className={`${inputClass} flex-1`} />
          </div>
          <datalist id="exercise-names">
            {exerciseNames.rows.map((r) => (
              <option key={String(r.exercise_name)} value={String(r.exercise_name)} />
            ))}
          </datalist>
          {[1, 2, 3].map((i) => (
            <div key={i} className="flex flex-wrap items-center gap-2">
              <span className="w-6 text-sm text-zinc-500">{i}.</span>
              <input name={`ex${i}`} list="exercise-names" placeholder="Exercise (start typing)" className={`${inputClass} min-w-64 flex-1`} required={i === 1} />
              <input name={`sets${i}`} type="number" min={1} max={20} placeholder="sets" defaultValue={3} className={`${inputClass} w-20`} />
              <input name={`reps${i}`} type="number" min={1} max={100} placeholder="reps" defaultValue={10} className={`${inputClass} w-20`} />
              <input name={`weight${i}`} type="number" min={0} step="0.5" placeholder="lbs (blank = bodyweight)" className={`${inputClass} w-52`} />
            </div>
          ))}
          <div>
            <button className={buttonClass}>Create plan</button>
          </div>
        </form>
      </Card>
    </>
  );
}
