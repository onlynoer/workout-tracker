import { connection } from "next/server";
import { Page, QueryCard } from "@/components/ui";
import { query } from "@/lib/db";

export default function Home() {
  return (
    <Page
      title="Dashboard"
      subtitle="Every panel below is a live query against the PostgreSQL database. Click “Show SQL” to see it."
    >
      <Dashboard />
    </Page>
  );
}

async function Dashboard() {
  await connection(); // render at request time, never at build time

  const counts = await query(
    "Rows per table",
    `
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
    ORDER BY row_count DESC
    `,
  );

  const users = await query(
    "Users and how consistently they train",
    `
    SELECT u.username, u.email, u.created_at::date AS joined,
           count(ws.session_id)                                   AS total_sessions,
           round(count(ws.session_id)
                 / greatest(1, (max(ws.session_date)::date - min(ws.session_date)::date) / 7.0), 1)
                                                                  AS sessions_per_week,
           max(ws.session_date)::date                             AS last_workout
    FROM users u
    LEFT JOIN workout_plans wp    ON wp.user_id = u.user_id
    LEFT JOIN plan_workouts pw    ON pw.plan_id = wp.plan_id
    LEFT JOIN workout_sessions ws ON ws.plan_workout_id = pw.plan_workout_id
    GROUP BY u.user_id
    ORDER BY u.created_at DESC
    `,
  );

  return (
    <div className="grid gap-6 lg:grid-cols-[1fr_2fr]">
      <QueryCard result={counts} description="How much data is in each table." />
      <QueryCard
        result={users}
        description="LEFT JOINs so users with no workouts still appear. Click a username to open their page."
        links={[{ column: "username", href: (r) => `/users/${encodeURIComponent(String(r.username))}` }]}
      />
    </div>
  );
}
