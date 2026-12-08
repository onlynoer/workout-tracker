import Link from "next/link";
import { Suspense, type ReactNode } from "react";
import type { Result, Row } from "@/lib/db";

/** Page shell. Content reads the database at request time, so it renders inside Suspense. */
export function Page({
  title,
  subtitle,
  children,
}: {
  title: string;
  subtitle?: ReactNode;
  children: ReactNode;
}) {
  return (
    <div className="mx-auto w-full max-w-6xl px-4 py-8">
      <h1 className="text-2xl font-semibold">{title}</h1>
      {subtitle && <p className="mt-1 text-zinc-500">{subtitle}</p>}
      <div className="mt-6 flex flex-col gap-6">
        <Suspense fallback={<p className="text-zinc-500">Loading…</p>}>{children}</Suspense>
      </div>
    </div>
  );
}

export function formatValue(v: unknown): ReactNode {
  if (v === null || v === undefined) return <span className="text-zinc-400">NULL</span>;
  if (v instanceof Date) {
    const iso = v.toISOString();
    return iso.endsWith("T00:00:00.000Z") ? iso.slice(0, 10) : v.toLocaleString();
  }
  if (typeof v === "boolean") return v ? "true" : "false";
  if (typeof v === "object") return JSON.stringify(v);
  return String(v);
}

export function SqlBlock({ sql, params }: { sql: string; params?: unknown[] }) {
  return (
    <div className="text-sm">
      <pre className="overflow-x-auto rounded-md bg-zinc-900 p-3 font-mono text-[13px] leading-relaxed text-emerald-300">
        {sql}
      </pre>
      {params && params.length > 0 && (
        <p className="mt-1 font-mono text-xs text-zinc-500">
          {params.map((p, i) => (
            <span key={i} className="mr-3">
              ${i + 1} = {JSON.stringify(p)}
            </span>
          ))}
        </p>
      )}
    </div>
  );
}

type LinkSpec = { column: string; href: (row: Row) => string };

export function ResultTable({
  rows,
  columns,
  links = [],
  highlight,
}: {
  rows: Row[];
  columns: string[];
  links?: LinkSpec[];
  highlight?: (row: Row) => boolean;
}) {
  if (rows.length === 0) return <p className="text-sm text-zinc-500">(0 rows)</p>;
  const cols = columns.length ? columns : Object.keys(rows[0]);
  return (
    <div className="overflow-x-auto rounded-md border border-zinc-200 dark:border-zinc-800">
      <table className="w-full text-left text-sm">
        <thead className="bg-zinc-100 dark:bg-zinc-900">
          <tr>
            {cols.map((c) => (
              <th key={c} className="whitespace-nowrap px-3 py-2 font-mono text-xs font-semibold">
                {c}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row, i) => (
            <tr
              key={i}
              className={`border-t border-zinc-200 dark:border-zinc-800 ${
                highlight?.(row) ? "bg-amber-100 dark:bg-amber-900/40" : ""
              }`}
            >
              {cols.map((c) => {
                const link = links.find((l) => l.column === c);
                return (
                  <td key={c} className="px-3 py-1.5 align-top">
                    {link ? (
                      <Link href={link.href(row)} className="text-blue-600 hover:underline dark:text-blue-400">
                        {formatValue(row[c])}
                      </Link>
                    ) : (
                      formatValue(row[c])
                    )}
                  </td>
                );
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** A titled result: what the query is for, the SQL (collapsible), and the rows it returned. */
export function QueryCard({
  result,
  description,
  links,
  highlight,
  children,
}: {
  result: Result;
  description?: ReactNode;
  links?: LinkSpec[];
  highlight?: (row: Row) => boolean;
  children?: ReactNode;
}) {
  return (
    <section className="rounded-lg border border-zinc-200 bg-white p-4 shadow-sm dark:border-zinc-800 dark:bg-zinc-950">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-lg font-semibold">{result.label}</h2>
        <span className="font-mono text-xs text-zinc-500">
          {result.rowCount} row{result.rowCount === 1 ? "" : "s"} · {result.ms} ms
        </span>
      </div>
      {description && <p className="mt-1 text-sm text-zinc-500">{description}</p>}
      <details className="group mt-3">
        <summary className="cursor-pointer select-none text-sm font-medium text-blue-600 dark:text-blue-400">
          <span className="group-open:hidden">Show SQL</span>
          <span className="hidden group-open:inline">Hide SQL</span>
        </summary>
        <div className="mt-2">
          <SqlBlock sql={result.sql} params={result.params} />
        </div>
      </details>
      <div className="mt-3">
        <ResultTable rows={result.rows} columns={result.columns} links={links} highlight={highlight} />
      </div>
      {children}
    </section>
  );
}

export function Card({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="rounded-lg border border-zinc-200 bg-white p-4 shadow-sm dark:border-zinc-800 dark:bg-zinc-950">
      <h2 className="mb-3 text-lg font-semibold">{title}</h2>
      {children}
    </section>
  );
}

export function Banner({ kind, children }: { kind: "ok" | "error"; children: ReactNode }) {
  return (
    <div
      className={`rounded-md border px-4 py-3 text-sm ${
        kind === "ok"
          ? "border-emerald-300 bg-emerald-50 text-emerald-900 dark:border-emerald-800 dark:bg-emerald-950 dark:text-emerald-200"
          : "border-red-300 bg-red-50 text-red-900 dark:border-red-800 dark:bg-red-950 dark:text-red-200"
      }`}
    >
      {children}
    </div>
  );
}

export const inputClass =
  "rounded-md border border-zinc-300 bg-white px-3 py-1.5 text-sm dark:border-zinc-700 dark:bg-zinc-900";
export const buttonClass =
  "rounded-md bg-blue-600 px-4 py-1.5 text-sm font-medium text-white hover:bg-blue-700 disabled:opacity-50";
export const dangerButtonClass =
  "rounded-md bg-red-600 px-4 py-1.5 text-sm font-medium text-white hover:bg-red-700";
