// The remote report store for the maintainer's interactive tools (report-queue.ts, reports-publish.ts): one binding,
// REPORTS_DB, through the maintainer's own Wrangler login, and an identity check before any command touches it.
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { getPlatformProxy } from "wrangler";
import type { Db } from "../src/db.ts";
import { REPORT_STORE_SCHEMA } from "../src/reports/evidence-artifact.ts";
import type { ModerationTarget } from "../src/reports/moderation-target.ts";

/**
 * A proxy over the ONE remote binding the maintainer named: a throwaway config that declares only REPORTS_DB, marked
 * remote, with the id typed at the console. The committed config and its placeholders are never edited.
 */
export async function remoteReportStore(t: Extract<ModerationTarget, { kind: "remote" }>) {
  const dir = mkdtempSync(join(tmpdir(), "mannerpath-reports-"));
  const configPath = join(dir, "wrangler.json");
  writeFileSync(configPath, JSON.stringify({
    name: `mannerpath-reports-moderation-${t.environment}`,
    compatibility_date: "2026-09-01",
    d1_databases: [{ binding: "REPORTS_DB", database_name: t.databaseName, database_id: t.databaseId, remote: true }],
  }));
  try {
    return { dir, proxy: await getPlatformProxy<{ REPORTS_DB: Db }>({ configPath, remoteBindings: true, persist: false }) };
  } catch (e) {
    rmSync(dir, { recursive: true, force: true });
    throw new Error(`remote report store ${t.databaseName} is unreachable; nothing was done, and there is no fallback (${(e as Error).message})`);
  }
}

/** The report store says what it is before any command touches it; a canonical database or an empty one is refused. */
export async function assertReportStore(db: Db): Promise<void> {
  let rows: { key: string; value: string }[];
  try {
    rows = (await db.prepare("SELECT key, value FROM report_store_meta").all<{ key: string; value: string }>()).results;
  } catch {
    throw new Error("this database is not a migrated report store (run npm run local:reports:migrate for local)");
  }
  const meta = Object.fromEntries(rows.map((r) => [r.key, r.value]));
  if (meta.store !== "mannerpath-reports" || meta.schema !== REPORT_STORE_SCHEMA) {
    throw new Error(`this database is not a ${REPORT_STORE_SCHEMA} report store`);
  }
}
