import { connection } from "next/server";
import { Card, Page, QueryCard, buttonClass, inputClass } from "@/components/ui";
import { query } from "@/lib/db";

type Props = { searchParams: Promise<{ q?: string; group?: string }> };

export default function ExercisesPage(props: Props) {
  return (
    <Page title="Exercise library" subtitle="872 exercises loaded from the wger open-source exercise database.">
      <Exercises {...props} />
    </Page>
  );
}

async function Exercises({ searchParams }: Props) {
  await connection();
  const { q = "", group = "" } = await searchParams;

  const groups = await query(
    "Muscle groups",
    `SELECT group_name FROM muscle_groups ORDER BY group_name`,
  );

  const results = await query(
    "Search exercises",
    `
    SELECT e.exercise_id, e.exercise_name, mg.group_name AS muscle_group,
           string_agg(DISTINCT q.equipment_name, ', ') AS equipment,
           e.license
    FROM exercises e
    JOIN muscle_groups mg           ON mg.muscle_group_id = e.muscle_group_id
    LEFT JOIN exercise_equipment ee ON ee.exercise_id = e.exercise_id
    LEFT JOIN equipment q           ON q.equipment_id = ee.equipment_id
    WHERE ($1::text = '' OR e.exercise_name ILIKE '%' || $1 || '%')
      AND ($2::text = '' OR mg.group_name = $2)
    GROUP BY e.exercise_id, mg.group_name
    ORDER BY e.exercise_name
    LIMIT 50
    `,
    [q, group],
  );

  return (
    <>
      <Card title="Search">
        <form className="flex flex-wrap gap-2">
          <input name="q" defaultValue={q} placeholder="Name contains… e.g. curl" className={`${inputClass} min-w-64 flex-1`} />
          <select name="group" defaultValue={group} className={inputClass}>
            <option value="">All muscle groups</option>
            {groups.rows.map((r) => (
              <option key={String(r.group_name)}>{String(r.group_name)}</option>
            ))}
          </select>
          <button className={buttonClass}>Search</button>
        </form>
      </Card>
      <QueryCard
        result={results}
        description="ILIKE does a case-insensitive name match. LEFT JOINs keep exercises that list no equipment. Showing the first 50."
        links={[{ column: "exercise_name", href: (r) => `/exercises/${r.exercise_id}` }]}
      />
    </>
  );
}
