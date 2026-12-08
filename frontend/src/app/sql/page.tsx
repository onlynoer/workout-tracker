import Link from "next/link";
import { connection } from "next/server";
import { Banner, Card, Page, QueryCard, buttonClass } from "@/components/ui";
import { transaction, type Result } from "@/lib/db";

type Props = { searchParams: Promise<{ q?: string }> };

const presets: { label: string; sql: string }[] = [
  {
    label: "Newest users",
    sql: `SELECT user_id, username, email, created_at\nFROM users\nORDER BY created_at DESC\nLIMIT 5;`,
  },
  {
    label: "Newest sessions",
    sql: `SELECT ws.session_id, u.username, pw.workout_name, ws.session_date, ws.duration_mins, ws.session_notes\nFROM workout_sessions ws\nJOIN plan_workouts pw ON pw.plan_workout_id = ws.plan_workout_id\nJOIN workout_plans wp ON wp.plan_id = pw.plan_id\nJOIN users u          ON u.user_id = wp.user_id\nORDER BY ws.session_id DESC\nLIMIT 5;`,
  },
  {
    label: "Sets in the newest session",
    sql: `SELECT se.session_id, e.exercise_name, es.set_number, es.repetitions, es.weight_lbs\nFROM exercise_sets es\nJOIN session_exercises se ON se.session_exercise_id = es.session_exercise_id\nJOIN plan_exercises pe    ON pe.plan_exercise_id = se.plan_exercise_id\nJOIN exercises e          ON e.exercise_id = pe.exercise_id\nWHERE se.session_id = (SELECT max(session_id) FROM workout_sessions)\nORDER BY pe.exercise_order, es.set_number;`,
  },
  {
    label: "Newest plans",
    sql: `SELECT wp.plan_id, u.username, wp.plan_name, wp.is_active, wp.created_at\nFROM workout_plans wp\nJOIN users u ON u.user_id = wp.user_id\nORDER BY wp.created_at DESC\nLIMIT 5;`,
  },
  {
    label: "Row counts",
    sql: `SELECT relname AS table_name, n_live_tup AS approx_rows\nFROM pg_stat_user_tables\nORDER BY n_live_tup DESC;`,
  },
];

export default function SqlPage(props: Props) {
  return (
    <Page
      title="SQL console"
      subtitle="Run your own query against the live database. Runs in a READ ONLY transaction with a 5 second timeout."
    >
      <Console {...props} />
    </Page>
  );
}

async function Console({ searchParams }: Props) {
  await connection();
  const { q = "" } = await searchParams;

  let result: Result | null = null;
  let error: string | null = null;
  if (q.trim()) {
    try {
      result = await transaction((run) => run("SQL console", q), { readOnly: true, rollback: true });
    } catch (e) {
      error = e instanceof Error ? e.message : String(e);
    }
  }

  return (
    <>
      <Card title="Query">
        <div className="mb-3 flex flex-wrap gap-2">
          {presets.map((p) => (
            <Link
              key={p.label}
              href={`/sql?q=${encodeURIComponent(p.sql)}`}
              className="rounded-full border border-zinc-300 px-3 py-1 text-xs hover:bg-zinc-100 dark:border-zinc-700 dark:hover:bg-zinc-900"
            >
              {p.label}
            </Link>
          ))}
        </div>
        <form className="flex flex-col gap-2">
          <textarea
            key={q}
            name="q"
            defaultValue={q}
            rows={8}
            spellCheck={false}
            placeholder="SELECT * FROM users LIMIT 5;"
            className="rounded-md border border-zinc-300 bg-zinc-900 p-3 font-mono text-[13px] text-emerald-300 dark:border-zinc-700"
          />
          <div>
            <button className={buttonClass}>Run</button>
          </div>
        </form>
      </Card>
      {error && <Banner kind="error">{error}</Banner>}
      {result && <QueryCard result={result} />}
    </>
  );
}
