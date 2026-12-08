import Link from "next/link";
import { connection } from "next/server";
import { logWorkout } from "@/app/actions";
import { Banner, Card, Page, QueryCard, buttonClass, inputClass } from "@/components/ui";
import { query } from "@/lib/db";

type Props = { searchParams: Promise<{ user?: string; workout?: string; error?: string }> };

export default function LogPage(props: Props) {
  return (
    <Page title="Log a workout" subtitle="Pick a user, pick a day from their active plan, then enter the sets you did.">
      <LogContent {...props} />
    </Page>
  );
}

async function LogContent({ searchParams }: Props) {
  await connection();
  const sp = await searchParams;
  const username = sp.user ?? "";

  const users = await query("Users", `SELECT username FROM users ORDER BY username`);

  return (
    <>
      {sp.error && <Banner kind="error">{sp.error}</Banner>}

      <Card title="1. Who is working out?">
        <form className="flex gap-2">
          <select name="user" defaultValue={username} className={inputClass}>
            <option value="">Choose a user…</option>
            {users.rows.map((r) => (
              <option key={String(r.username)}>{String(r.username)}</option>
            ))}
          </select>
          <button className={buttonClass}>Next</button>
        </form>
      </Card>

      {username && <PickWorkout username={username} workoutId={sp.workout} />}
    </>
  );
}

async function PickWorkout({ username, workoutId }: { username: string; workoutId?: string }) {
  const days = await query(
    "Days in the active plan",
    `
    SELECT pw.plan_workout_id, wp.plan_name, pw.workout_name
    FROM users u
    JOIN workout_plans wp ON wp.user_id = u.user_id AND wp.is_active
    JOIN plan_workouts pw ON pw.plan_id = wp.plan_id
    WHERE u.username = $1
    ORDER BY pw.workout_order
    `,
    [username],
  );

  return (
    <>
      <QueryCard result={days} description="2. Pick which day you did.">
        {days.rowCount === 0 ? (
          <p className="mt-3 text-sm">
            This user has no active plan yet.{" "}
            <Link href={`/users/${encodeURIComponent(username)}`} className="text-blue-600 hover:underline">
              Create one on their page
            </Link>
            .
          </p>
        ) : (
          <div className="mt-3 flex flex-wrap gap-2">
            {days.rows.map((d) => {
              const id = String(d.plan_workout_id);
              return (
                <Link
                  key={id}
                  href={`/log?user=${encodeURIComponent(username)}&workout=${id}`}
                  className={`rounded-md border px-3 py-1.5 text-sm ${
                    id === workoutId
                      ? "border-blue-600 bg-blue-600 text-white"
                      : "border-zinc-300 hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-900"
                  }`}
                >
                  {String(d.workout_name)}
                </Link>
              );
            })}
          </div>
        )}
      </QueryCard>

      {workoutId && days.rows.some((d) => String(d.plan_workout_id) === workoutId) && (
        <EnterSets username={username} workoutId={Number(workoutId)} />
      )}
    </>
  );
}

async function EnterSets({ username, workoutId }: { username: string; workoutId: number }) {
  const exercises = await query(
    "Exercises prescribed for this day",
    `
    SELECT pe.plan_exercise_id, pe.exercise_order, e.exercise_name,
           pe.target_sets, pe.target_reps, pe.target_weight_lbs
    FROM plan_exercises pe
    JOIN exercises e ON e.exercise_id = pe.exercise_id
    WHERE pe.plan_workout_id = $1
    ORDER BY pe.exercise_order
    `,
    [workoutId],
  );

  return (
    <Card title="3. Enter what you did">
      <p className="mb-4 text-sm text-zinc-500">
        Pre-filled with the plan&apos;s targets. Clear a set&apos;s reps to skip it. Saving runs one transaction:
        INSERT into workout_sessions, then session_exercises, then exercise_sets.
      </p>
      <form action={logWorkout} className="flex flex-col gap-5">
        <input type="hidden" name="username" value={username} />
        <input type="hidden" name="plan_workout_id" value={workoutId} />
        {exercises.rows.map((ex) => {
          const id = Number(ex.plan_exercise_id);
          return (
            <fieldset key={id} className="rounded-md border border-zinc-200 p-3 dark:border-zinc-800">
              <legend className="px-1 font-medium">
                {String(ex.exercise_name)}{" "}
                <span className="text-sm font-normal text-zinc-500">
                  (target {String(ex.target_sets)} × {String(ex.target_reps)}
                  {ex.target_weight_lbs != null ? ` @ ${ex.target_weight_lbs} lbs` : ", bodyweight"})
                </span>
              </legend>
              <input type="hidden" name="plan_exercise_id" value={id} />
              <div className="flex flex-col gap-2">
                {Array.from({ length: Number(ex.target_sets) }, (_, n) => (
                  <div key={n} className="flex items-center gap-2 text-sm">
                    <span className="w-12 text-zinc-500">Set {n + 1}</span>
                    <input name={`reps_${id}`} type="number" min={0} max={200} defaultValue={String(ex.target_reps)} className={`${inputClass} w-20`} />
                    <span className="text-zinc-500">reps @</span>
                    <input name={`weight_${id}`} type="number" min={0} step="0.5" defaultValue={ex.target_weight_lbs != null ? String(ex.target_weight_lbs) : "0"} className={`${inputClass} w-24`} />
                    <span className="text-zinc-500">lbs</span>
                  </div>
                ))}
              </div>
            </fieldset>
          );
        })}
        <div className="flex flex-wrap gap-3">
          <input name="duration_mins" type="number" min={1} max={600} placeholder="Duration (mins)" defaultValue={45} className={`${inputClass} w-40`} />
          <input name="session_notes" placeholder="Notes (optional)" className={`${inputClass} flex-1`} />
        </div>
        <div>
          <button className={buttonClass}>Save workout</button>
        </div>
      </form>
    </Card>
  );
}
