import Link from "next/link";
import { notFound } from "next/navigation";
import { connection } from "next/server";
import { deleteSession } from "@/app/actions";
import { Banner, Card, Page, QueryCard, dangerButtonClass } from "@/components/ui";
import { query } from "@/lib/db";

type Props = {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ created?: string }>;
};

export default function SessionPage(props: Props) {
  return (
    <Page title="Workout session">
      <SessionContent {...props} />
    </Page>
  );
}

async function SessionContent({ params, searchParams }: Props) {
  await connection();
  const id = Number((await params).id);
  const { created } = await searchParams;
  if (!Number.isInteger(id)) notFound();

  const session = await query(
    "Session",
    `
    SELECT ws.session_id, u.username, wp.plan_name, pw.workout_name,
           ws.session_date, ws.duration_mins, ws.session_notes
    FROM workout_sessions ws
    JOIN plan_workouts pw ON pw.plan_workout_id = ws.plan_workout_id
    JOIN workout_plans wp ON wp.plan_id = pw.plan_id
    JOIN users u          ON u.user_id = wp.user_id
    WHERE ws.session_id = $1
    `,
    [id],
  );
  if (session.rowCount === 0) notFound();
  const username = String(session.rows[0].username);

  const sets = await query(
    "Sets logged in this session",
    `
    SELECT e.exercise_name, es.set_id, es.set_number, es.repetitions, es.weight_lbs,
           es.repetitions * es.weight_lbs AS volume_lbs
    FROM session_exercises se
    JOIN plan_exercises pe ON pe.plan_exercise_id = se.plan_exercise_id
    JOIN exercises e       ON e.exercise_id = pe.exercise_id
    JOIN exercise_sets es  ON es.session_exercise_id = se.session_exercise_id
    WHERE se.session_id = $1
    ORDER BY pe.exercise_order, es.set_number
    `,
    [id],
  );

  return (
    <>
      {created && (
        <Banner kind="ok">
          Workout saved. These rows were just inserted. See the INSERT statements on the{" "}
          <Link href="/queries" className="font-medium underline">
            Query log
          </Link>
          , or check them yourself in the{" "}
          <Link
            href={`/sql?q=${encodeURIComponent(`SELECT * FROM workout_sessions ORDER BY session_id DESC LIMIT 5;`)}`}
            className="font-medium underline"
          >
            SQL console
          </Link>
          .
        </Banner>
      )}
      <QueryCard
        result={session}
        links={[{ column: "username", href: () => `/users/${encodeURIComponent(username)}` }]}
      />
      <QueryCard result={sets} description="Joins session_exercises → plan_exercises → exercises → exercise_sets." />
      <Card title="Delete this session">
        <p className="mb-3 text-sm text-zinc-500">
          Runs DELETE FROM workout_sessions. Its session_exercises and exercise_sets rows go too, via ON DELETE CASCADE.
        </p>
        <form action={deleteSession}>
          <input type="hidden" name="session_id" value={id} />
          <button className={dangerButtonClass}>Delete session {id}</button>
        </form>
      </Card>
    </>
  );
}
