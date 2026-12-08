import { notFound } from "next/navigation";
import { connection } from "next/server";
import { Page, QueryCard } from "@/components/ui";
import { query } from "@/lib/db";

type Props = { params: Promise<{ id: string }> };

export default function ExercisePage(props: Props) {
  return (
    <Page title="Exercise detail">
      <Exercise {...props} />
    </Page>
  );
}

async function Exercise({ params }: Props) {
  await connection();
  const id = Number((await params).id);
  if (!Number.isInteger(id)) notFound();

  const exercise = await query(
    "Exercise",
    `
    SELECT e.exercise_id, e.exercise_name, mg.group_name AS muscle_group,
           ds.source_name, e.external_id, e.source_author, e.license
    FROM exercises e
    JOIN muscle_groups mg     ON mg.muscle_group_id = e.muscle_group_id
    LEFT JOIN data_sources ds ON ds.source_id = e.source_id
    WHERE e.exercise_id = $1
    `,
    [id],
  );
  if (exercise.rowCount === 0) notFound();

  const description = await query(
    "Description",
    `SELECT description FROM exercises WHERE exercise_id = $1`,
    [id],
  );

  const muscles = await query(
    "Muscles worked",
    `
    SELECT m.muscle_name, m.common_name,
           CASE WHEN em.is_primary THEN 'primary' ELSE 'secondary' END AS role,
           CASE WHEN m.is_front THEN 'front' ELSE 'back' END AS side
    FROM exercise_muscles em
    JOIN muscles m ON m.muscle_id = em.muscle_id
    WHERE em.exercise_id = $1
    ORDER BY em.is_primary DESC, m.muscle_name
    `,
    [id],
  );

  const equipment = await query(
    "Equipment needed",
    `
    SELECT q.equipment_name
    FROM exercise_equipment ee
    JOIN equipment q ON q.equipment_id = ee.equipment_id
    WHERE ee.exercise_id = $1
    ORDER BY q.equipment_name
    `,
    [id],
  );

  const popularity = await query(
    "Users with this exercise in a plan",
    `
    SELECT u.username, wp.plan_name, pw.workout_name, wp.is_active
    FROM plan_exercises pe
    JOIN plan_workouts pw ON pw.plan_workout_id = pe.plan_workout_id
    JOIN workout_plans wp ON wp.plan_id = pw.plan_id
    JOIN users u          ON u.user_id = wp.user_id
    WHERE pe.exercise_id = $1
    ORDER BY u.username, wp.plan_name
    `,
    [id],
  );

  return (
    <>
      <QueryCard result={exercise} />
      <QueryCard result={description} />
      <div className="grid gap-6 md:grid-cols-2">
        <QueryCard result={muscles} description="Many-to-many through exercise_muscles." />
        <QueryCard result={equipment} description="Many-to-many through exercise_equipment." />
      </div>
      <QueryCard
        result={popularity}
        links={[{ column: "username", href: (r) => `/users/${encodeURIComponent(String(r.username))}` }]}
      />
    </>
  );
}
