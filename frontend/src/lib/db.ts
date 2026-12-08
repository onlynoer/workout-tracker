// Postgres access for the whole app.
// Every statement goes through run(), which records it in an in-memory query log
// (shown on the /queries page) so the demo can show exactly what SQL was executed.
import { Pool, type PoolClient, type FieldDef, type QueryResult } from "pg";

export type Row = Record<string, unknown>;

export type Result = {
  label: string;
  sql: string;
  params: unknown[];
  rows: Row[];
  columns: string[];
  rowCount: number;
  ms: number;
};

export type LogEntry = Omit<Result, "rows" | "columns"> & {
  id: number;
  at: Date;
  error?: string;
};

// Keep one pool and one log across hot reloads in dev.
const g = globalThis as unknown as {
  pgPool?: Pool;
  queryLog?: LogEntry[];
  queryLogId?: number;
};

const pool = (g.pgPool ??= new Pool({
  connectionString:
    process.env.DATABASE_URL ??
    "postgresql://fitness:fitness@localhost:5432/fitness_tracker",
  max: 5,
}));

const log = (g.queryLog ??= []);

export function getQueryLog(): LogEntry[] {
  return [...log].reverse();
}

export function clearQueryLog() {
  log.length = 0;
}

// Strip the common leading indentation so SQL written inside template literals displays cleanly.
function dedent(text: string): string {
  const lines = text.replace(/^\n+|\s+$/g, "").split("\n");
  const indent = Math.min(
    ...lines.filter((l) => l.trim()).map((l) => l.match(/^ */)![0].length),
  );
  return lines.map((l) => l.slice(indent)).join("\n");
}

async function run(
  executor: Pool | PoolClient,
  label: string,
  text: string,
  params: unknown[] = [],
): Promise<Result> {
  const sql = dedent(text);
  const start = performance.now();
  const entry: LogEntry = {
    id: (g.queryLogId = (g.queryLogId ?? 0) + 1),
    at: new Date(),
    label,
    sql,
    params,
    rowCount: 0,
    ms: 0,
  };
  try {
    // With no params pg uses the simple protocol, which also allows several statements (SQL console);
    // that returns an array of results, and we show the last one.
    const raw: QueryResult | QueryResult[] = params.length
      ? await executor.query(sql, params)
      : await executor.query(sql);
    const res = Array.isArray(raw) ? raw[raw.length - 1] : raw;
    entry.ms = Math.round(performance.now() - start);
    entry.rowCount = res.rowCount ?? res.rows.length;
    return {
      label,
      sql,
      params,
      rows: res.rows,
      columns: (res.fields ?? []).map((f: FieldDef) => f.name),
      rowCount: entry.rowCount,
      ms: entry.ms,
    };
  } catch (e) {
    entry.ms = Math.round(performance.now() - start);
    entry.error = e instanceof Error ? e.message : String(e);
    throw e;
  } finally {
    log.push(entry);
    if (log.length > 200) log.shift();
  }
}

/** Run one statement on the pool. */
export function query(label: string, sql: string, params: unknown[] = []) {
  return run(pool, label, sql, params);
}

/** Run several statements in one transaction (BEGIN ... COMMIT, or ROLLBACK on error). */
export async function transaction<T>(
  fn: (q: typeof query) => Promise<T>,
  opts: { readOnly?: boolean; rollback?: boolean } = {},
): Promise<T> {
  const client = await pool.connect();
  const q = (label: string, sql: string, params: unknown[] = []) =>
    run(client, label, sql, params);
  try {
    await q("Start transaction", opts.readOnly ? "BEGIN READ ONLY" : "BEGIN");
    if (opts.readOnly) await q("Limit query time", "SET LOCAL statement_timeout = '5s'");
    const out = await fn(q);
    await q(opts.rollback ? "Roll back" : "Commit", opts.rollback ? "ROLLBACK" : "COMMIT");
    return out;
  } catch (e) {
    await q("Roll back", "ROLLBACK").catch(() => {});
    throw e;
  } finally {
    client.release();
  }
}
