import { connection } from "next/server";
import { clearLog } from "@/app/actions";
import { Page, SqlBlock, buttonClass } from "@/components/ui";
import { getQueryLog } from "@/lib/db";

export default function QueriesPage() {
  return (
    <Page
      title="Query log"
      subtitle="Every SQL statement the app has sent to PostgreSQL, newest first (kept in memory, last 200)."
    >
      <Log />
    </Page>
  );
}

const WRITE = /^\s*(INSERT|UPDATE|DELETE)/i;
const TX = /^\s*(BEGIN|COMMIT|ROLLBACK|SET)/i;

async function Log() {
  await connection();
  const entries = getQueryLog();

  return (
    <>
      <form action={clearLog}>
        <button className={buttonClass}>Clear log</button>
      </form>
      {entries.length === 0 && <p className="text-zinc-500">No queries yet. Open another page and come back.</p>}
      <ol className="flex flex-col gap-3">
        {entries.map((e) => {
          const kind = e.error ? "error" : WRITE.test(e.sql) ? "write" : TX.test(e.sql) ? "tx" : "read";
          const badge = {
            error: "bg-red-600",
            write: "bg-amber-600",
            tx: "bg-zinc-500",
            read: "bg-emerald-600",
          }[kind];
          return (
            <li
              key={e.id}
              className="rounded-lg border border-zinc-200 bg-white p-3 dark:border-zinc-800 dark:bg-zinc-950"
            >
              <div className="mb-2 flex flex-wrap items-center gap-2 text-sm">
                <span className={`rounded px-2 py-0.5 text-xs font-semibold uppercase text-white ${badge}`}>{kind}</span>
                <span className="font-medium">{e.label}</span>
                <span className="ml-auto font-mono text-xs text-zinc-500">
                  #{e.id} · {e.at.toLocaleTimeString()} · {e.rowCount} row{e.rowCount === 1 ? "" : "s"} · {e.ms} ms
                </span>
              </div>
              <SqlBlock sql={e.sql} params={e.params} />
              {e.error && <p className="mt-1 text-sm text-red-600">{e.error}</p>}
            </li>
          );
        })}
      </ol>
    </>
  );
}
