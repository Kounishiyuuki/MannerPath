// The v1.0 (8) PRODUCTION plan for photo-less reports (docs/release/V1_PRODUCTION_INTAKE.md). LOCAL ONLY: it makes no
// network call, runs no wrangler command and changes nothing remote. It writes the deploy config to git-ignored
// `.wrangler/production-v1/worker.jsonc` and prints the ordered launch, stop and rollback steps.
//
//   npm run production:v1-plan
//
// The config is the committed `env.production` with the reviewed v1.0 values below, so nothing is typed by hand:
// - no R2 binding (it only serves the source check, which has no cron here; R2 is out of scope);
// - the committed production database IDs, unchanged;
// - App Attest `production`, build 8, conservative registration caps and CHALLENGE_RATE_LIMITER;
// - the five-minute retention run (90-day minimization) as the only cron;
// - REPORT_REGISTRATION always `paused`, and no REPORT_APP_ATTEST_APP_ID: it is a secret, so deleting it stops all
//   intake at once without a deploy (docs/SECRETS_AND_ROTATION.md).
// Opening registration is printed only when the current report terms are an approved, non-draft version with
// publication rights (Issue #124). Consent to the draft never becomes a publication right (src/reports/terms.ts).
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { parseJsonc } from "./disposable-env.ts";
import { CURRENT_REPORT_TERMS, type ReviewedTerms } from "../src/reports/terms.ts";
import { validRetentionCron } from "../src/reports/photo-policy.ts";

export const PRODUCTION_WORKER = "mannerpath-api-production";
/** Reviewed v1.0 values (2026-11-05). Each change is a reviewed PR, not a command-line flag. */
export const V1_PRODUCTION = {
  attestEnvironment: "production",
  bundleVersions: "10",
  // Half of staging's caps while CPU headroom and the limiter's 429 are unverified (§2 of the runbook).
  registrationMaxPerHour: 5,
  registrationMaxPerDay: 20,
  // Account-unique; staging uses 9801.
  limiterNamespace: "9802",
  limiterLimit: 60,
  // One bounded pass per five minutes; daily ten-row cleanup cannot keep up with even one key.
  // This is a generated proposal only, not proof of CPU/D1 quota headroom or an enabled trigger.
  retentionCron: "2-57/5 * * * *",
} as const;

export function productionConfig(committed: any, apiDir: string) {
  const prod = committed.env?.production;
  if (prod?.name !== PRODUCTION_WORKER) throw new Error(`wrangler.jsonc env.production must be ${PRODUCTION_WORKER}`);
  if (prod.vars?.REPORT_ATTESTATION !== "required") throw new Error("env.production must keep REPORT_ATTESTATION=required");
  if (prod.vars?.REPORT_REGISTRATION !== "paused") throw new Error("env.production must commit REPORT_REGISTRATION=paused");
  const [db, reports] = prod.d1_databases ?? [];
  if (db?.binding !== "DB" || reports?.binding !== "REPORTS_DB") throw new Error("env.production must bind DB then REPORTS_DB");
  if (!validRetentionCron(V1_PRODUCTION.retentionCron)) throw new Error("retention cron is malformed");
  const d1 = (d: any) => ({ binding: d.binding, database_name: d.database_name, database_id: d.database_id, migrations_dir: `${apiDir}/${d.migrations_dir}` });
  return {
    $schema: `${apiDir}/node_modules/wrangler/config-schema.json`,
    name: PRODUCTION_WORKER,
    main: `${apiDir}/${committed.main}`,
    compatibility_date: committed.compatibility_date,
    workers_dev: true,
    preview_urls: false,
    observability: prod.observability,
    vars: {
      ...prod.vars,
      REPORT_REGISTRATION: "paused",
      REPORT_APP_ATTEST_ENVIRONMENT: V1_PRODUCTION.attestEnvironment,
      REPORT_APP_ATTEST_BUNDLE_VERSIONS: V1_PRODUCTION.bundleVersions,
      REPORT_REGISTRATION_MAX_PER_HOUR: String(V1_PRODUCTION.registrationMaxPerHour),
      REPORT_REGISTRATION_MAX_PER_DAY: String(V1_PRODUCTION.registrationMaxPerDay),
      REPORT_RETENTION: "cleanup",
      REPORT_RETENTION_CRON: V1_PRODUCTION.retentionCron,
    },
    ratelimits: [{ name: "CHALLENGE_RATE_LIMITER", namespace_id: V1_PRODUCTION.limiterNamespace,
      simple: { limit: V1_PRODUCTION.limiterLimit, period: 60 } }],
    triggers: { crons: [V1_PRODUCTION.retentionCron] },
    d1_databases: [d1(db), d1(reports)],
  };
}

/** Why registration may not open yet; empty when the terms allow it. */
export function intakeBlockers(terms: ReviewedTerms = CURRENT_REPORT_TERMS): string[] {
  const problems: string[] = [];
  if (terms.version.endsWith(".draft")) problems.push(`current terms ${terms.version} are the draft (Issue #124 open)`);
  if (terms.publicationRights !== "granted") problems.push(`current terms grant no publication rights (${terms.publicationRights})`);
  return problems;
}

export function productionSteps(blockers: string[], config: Pick<ReturnType<typeof productionConfig>, "d1_databases">): { launch: string[]; stop: string[]; rollback: string[] } {
  // Fixed binding tokens keep commands shell-safe; the selected config supplies the reviewed identities.
  const databases = config.d1_databases;
  if (!Array.isArray(databases) || databases.length !== 2
    || ["DB", "REPORTS_DB"].some(binding => databases.filter(d => d.binding === binding).length !== 1)
    || databases.some(d => typeof d.database_name !== "string" || !d.database_name.trim()
      || typeof d.database_id !== "string" || !d.database_id.trim())
    || new Set(databases.map(d => d.database_name)).size !== 2
    || new Set(databases.map(d => d.database_id)).size !== 2
    || databases.some(d => databases.some(other => other !== d && d.database_name === other.binding))) {
    throw new Error("production plan requires unambiguous configured DB and REPORTS_DB identities");
  }
  const C = "-c .wrangler/production-v1/worker.jsonc";
  const launch = [
    "# 0. Separately authorized staged checks, NOT strictly read-only: migrations list can CREATE its ledger;",
    "# production:v1-check also sends conditional POST probes. For SELECT/GET-only evidence use",
    "# docs/release/PRODUCTION_ADMIN_GATE_PROCEDURE.md before running any commands below.",
    `npx wrangler d1 migrations list REPORTS_DB ${C} --remote`,
    `npx wrangler d1 migrations list DB ${C} --remote`,
    `npx wrangler secret list ${C}`,
    "# 1. Back up: note the D1 Time Travel bookmark of both databases (Free keeps 7 days).",
    `npx wrangler d1 time-travel info REPORTS_DB ${C}`,
    `npx wrangler d1 time-travel info DB ${C}`,
    "npm run production:v1-check -- --stage before-db   # also requires Lane 2's review of each unapplied migration",
    "# 2. Migrations, only after before-db PASSes (exactly the expected, Lane 2-approved files on both databases):",
    `npx wrangler d1 migrations apply REPORTS_DB ${C} --remote`,
    `npx wrangler d1 migrations apply DB ${C} --remote`,
    "npm run production:v1-check -- --stage after-db",
    "# 3. The two peppers, interactively (never on the command line).",
    `npx wrangler secret put REPORT_SUBMITTER_PEPPER ${C}`,
    `npx wrangler secret put RATE_LIMIT_KEY_PEPPER ${C}`,
    "# 4. Deploy. Without the App ID intake is closed: /v1/config available:false, report routes 503 attestationUnavailable.",
    `npx wrangler deploy ${C}`,
    "npm run production:v1-check -- --stage after-deploy",
  ];
  if (blockers.length > 0) {
    launch.push(`# 5. BLOCKED — no App ID, registration paused: ${blockers.join("; ")}.`);
  } else {
    launch.push(
      "# 5. Open intake (operator approval): the App ID, then REPORT_REGISTRATION=enabled in the generated file only.",
      `npx wrangler secret put REPORT_APP_ATTEST_APP_ID ${C}   # 58A7G4U27M.com.kounishiyuuki.MannerPath (not confidential)`,
      `npx wrangler deploy ${C}`,
      "npm run production:v1-check -- --stage after-intake",
      "# 6. First 24h: watch 1102, CPU, 429 and duplicates against the stop criteria (runbook §3).",
    );
  }
  const stop = [
    "# Stop ALL intake, existing keys included, without a deploy (fail-closed: 503 attestationUnavailable, available:false);",
    "# it deletes the App ID after wrangler's own confirmation, then runs the `stopped` preflight:",
    "npm run production:v1-stop",
    "# Stop only new keys: re-run this plan (paused) and deploy.",
    `npx wrangler deploy ${C}`,
  ];
  const OFF = "-c .wrangler/production-v1/retention-off.jsonc", NO_CRON = "-c .wrangler/production-v1/no-cron.jsonc";
  const rollback = [
    "# Worker, to a version older than this plan (e.g. 2026-10-05, which binds R2 and predates the unexpectedCron guard).",
    "# Cron Triggers are not versioned: remove the retention Cron before the rollback, and stop ALL intake before",
    "# retention is switched off (paused registration still lets existing keys submit). Each CHECKPOINT is a manual gate.",
    "npm run production:v1-stop",
    "# CHECKPOINT: the stopped preflight above printed PASS. Otherwise STOP HERE: do not switch retention off or roll back.",
    `npx wrangler deploy ${OFF}`,
    "npm run production:v1-check -- --stage stopped",
    "# CHECKPOINT: PASS (intake still closed) — otherwise STOP HERE.",
    `npx wrangler triggers deploy ${NO_CRON}`,
    "# CHECKPOINT: at least 20 minutes after the line above, an operator confirmed in the dashboard: Triggers empty, no run",
    "#   other than `disabled` since, no next scheduled run. Until then do NOT roll back; this plan cannot wait or check for you.",
    "npm run production:v1-check -- --stage stopped",
    "# CHECKPOINT: PASS — otherwise STOP HERE.",
    `npx wrangler deployments list ${C}`,
    `npx wrangler rollback <version-id> ${C}   # an explicit ID: without one it returns to the retention-off v1 version`,
    `npx wrangler secret list ${C}`,
    "# CHECKPOINT: REPORT_APP_ATTEST_APP_ID is absent after the rollback. If it is back, RE-DELETE the App ID; never restore it here.",
    "# REPORTS_DB 0011 only (photo-only gate returns; no new-spot export without photos):",
    `npx wrangler d1 execute REPORTS_DB ${C} --remote --file migrations-reports-rollback/0011_new_spot_independent_evidence.sql`,
    "# Anything else: D1 Time Travel restore to the bookmark from step 1 (loses every write after it).",
  ];
  return { launch, stop, rollback };
}

/** The rollback configs (runbook §4): the same Worker with retention off, then also without the Cron. */
export function rollbackConfigs(config: any): { retentionOff: any; noCron: any } {
  const retentionOff = { ...structuredClone(config), vars: { ...config.vars, REPORT_RETENTION: "off" } };
  return { retentionOff, noCron: { ...structuredClone(retentionOff), triggers: { crons: [] } } };
}

function main(argv: string[]) {
  if (argv.length > 0) throw new Error("production:v1-plan takes no arguments; its values are reviewed constants");
  const apiDir = fileURLToPath(new URL("..", import.meta.url)).replace(/\/$/, "");
  const outDir = `${apiDir}/.wrangler/production-v1`;
  const config = productionConfig(parseJsonc(readFileSync(`${apiDir}/wrangler.jsonc`, "utf8")), apiDir);
  const blockers = intakeBlockers();
  const { launch, stop, rollback } = productionSteps(blockers, config);
  mkdirSync(outDir, { recursive: true });
  writeFileSync(`${outDir}/worker.jsonc`, JSON.stringify(config, null, 2) + "\n");
  const { retentionOff, noCron } = rollbackConfigs(config);
  writeFileSync(`${outDir}/retention-off.jsonc`, JSON.stringify(retentionOff, null, 2) + "\n");
  writeFileSync(`${outDir}/no-cron.jsonc`, JSON.stringify(noCron, null, 2) + "\n");
  console.log(`wrote ${outDir}/worker.jsonc (worker ${PRODUCTION_WORKER}, no R2, retention cron only, registration paused)`);
  console.log(["", "## launch", ...launch, "", "## stop", ...stop, "", "## rollback", ...rollback].join("\n"));
  if (blockers.length > 0) process.exitCode = 2;
}
if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) main(process.argv.slice(2));
