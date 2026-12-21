// Deployment configuration guard (docs/OPERATIONS.md, services/AGENTS.md).
//
// These assertions are about what may be *committed*, not about what a maintainer does at the
// console: only production may point at its provisioned databases; no environment may hold a secret, commit the
// App Attest App ID (its App ID prefix is usually the Team ID), or accept unattested reports remotely (Issue #37).
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, existsSync } from "node:fs";
import { configBody } from "../src/config/dto.ts";
import { attestationConfig } from "../src/reports/attestation.ts";

const PLACEHOLDER_DATABASE_ID = "00000000-0000-0000-0000-000000000000";
/** REPORTS_DB's placeholder differs from DB's only so the two never share wrangler's local state (ADR-0014). */
const PLACEHOLDER_REPORTS_DATABASE_ID = "00000000-0000-0000-0000-000000000001";
/** Reviewed staging-only databases, created 2026-11-04 (docs/release/V1_PHOTO_FREE_STAGING_E2E.md §3); never production's or the probe's. */
const STAGING = { db: "86435c50-daf0-4d6a-b792-ae5ecdba84cd", reports: "2a6e9bf2-4bc1-4394-885b-745d76c80158" };
const CONFIG = new URL("../wrangler.jsonc", import.meta.url);

/** Minimal JSONC reader: strips // and /* *\/ comments outside of string literals. */
function readJsonc(url: URL): any {
  const src = readFileSync(url, "utf8");
  let out = "";
  let inString = false;
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (inString) {
      out += c;
      if (c === "\\") { out += src[++i] ?? ""; continue; }
      if (c === '"') inString = false;
      continue;
    }
    if (c === '"') { inString = true; out += c; continue; }
    if (c === "/" && src[i + 1] === "/") { while (i < src.length && src[i] !== "\n") i++; out += "\n"; continue; }
    if (c === "/" && src[i + 1] === "*") { i += 2; while (i < src.length && !(src[i] === "*" && src[i + 1] === "/")) i++; i++; continue; }
    out += c;
  }
  return JSON.parse(out);
}

const config = readJsonc(CONFIG);
const environments: [string, any][] = [
  ["<top level>", config],
  ...Object.entries(config.env ?? {}).map(([name, env]) => [name, env] as [string, any]),
];

test("staging and production-like environments exist and are distinctly named", () => {
  assert.deepEqual(Object.keys(config.env), ["staging", "production"]);
  const names = environments.map(([, env]) => env.name);
  assert.deepEqual(names, ["mannerpath-api", "mannerpath-api-staging", "mannerpath-api-production"]);
  assert.equal(new Set(names).size, names.length);
});

test("production and staging bind their provisioned databases; local retains placeholders", () => {
  for (const [name, env] of environments) {
    const databases = env.d1_databases;
    assert.equal(Array.isArray(databases) && databases.length === 2, true, `${name}: two D1 bindings (DB, REPORTS_DB)`);
    const [db, reports] = databases;
    assert.equal(db.binding, "DB", `${name}: binding name`);
    assert.equal(db.migrations_dir, "migrations", `${name}: migrations dir`);
    assert.equal(db.database_id, name === "production" ? "9908396f-5c6f-4872-b0bf-03e03f405aad" : name === "staging" ? STAGING.db : PLACEHOLDER_DATABASE_ID, `${name}: canonical database_id must match the reviewed target`);
    assert.equal(reports.binding, "REPORTS_DB", `${name}: report store binding name`);
    assert.equal(reports.migrations_dir, "migrations-reports", `${name}: report store migrations dir`);
    assert.equal(reports.database_id, name === "production" ? "e641b1df-8042-4522-8463-804c6ba57868" : name === "staging" ? STAGING.reports : PLACEHOLDER_REPORTS_DATABASE_ID, `${name}: REPORTS_DB database_id must match the reviewed target`);
  }
});

// ADR-0014 §23: a blue/green cutover changes the canonical `DB` binding and nothing else. These hold for any future
// committed IDs too: the two bindings never name one database, never share a migration stream, and the report store
// is never named like a blue/green slot, so a config edit that swaps REPORTS_DB along with DB stands out in review.
test("DB and REPORTS_DB are separate databases with separate migration streams in every environment (ADR-0014)", () => {
  for (const [name, env] of environments) {
    const [db, reports] = env.d1_databases;
    assert.notEqual(db.database_id, reports.database_id, `${name}: DB and REPORTS_DB must never be one database`);
    assert.notEqual(db.database_name, reports.database_name, `${name}: distinct database names`);
    assert.notEqual(db.migrations_dir, reports.migrations_dir, `${name}: distinct migration streams`);
    assert.equal(reports.database_name, `${db.database_name.replace(/-(blue|green)(-[0-9]{8})?$/, "")}-reports`, `${name}: REPORTS_DB name is stable, not a blue/green slot`);
    assert.doesNotMatch(reports.database_name, /(blue|green)/i, `${name}: the report store is never a blue/green slot`);
  }
  const reportIds = environments.map(([, env]) => env.d1_databases[1].database_id);
  const dataIds = environments.map(([, env]) => env.d1_databases[0].database_id);
  for (const id of reportIds) assert.equal(dataIds.includes(id), false, "a REPORTS_DB id is never any environment's DB id");
});

function assertCommittedVars(name: string, vars: Record<string, unknown>): void {
  // Never attach env values to an assertion: node:test would print a newly committed secret.
  const allowed = name === "<top level>" ? '["REPORT_ATTESTATION"]' : '["REPORT_ATTESTATION","REPORT_REGISTRATION"]';
  assert.equal(JSON.stringify(Object.keys(vars).sort()) === allowed, true, `${name}: committed vars allowlist`);
  if (name !== "<top level>") assert.equal(vars.REPORT_REGISTRATION === "paused", true, `${name}: registration remains paused`);
  assert.equal(vars.REPORT_ATTESTATION === (name === "<top level>" ? "disabled" : "required"), true, `${name}: committed attestation policy`);
}

test("no environment commits a secret, and every var is non-secret", () => {
  const secretish = /pepper|secret|token|password|credential|api[_-]?key|private/i;
  for (const [name, env] of environments) {
    // An innocently named var could also hold a credential: additions need deliberate review.
    assertCommittedVars(name, env.vars ?? {});
    for (const key of Object.keys(env.vars ?? {})) {
      assert.equal(secretish.test(key), false, `${name}: ${key} belongs in \`wrangler secret put\`, not vars`);
    }
  }
  assert.equal(existsSync(new URL("../.dev.vars", import.meta.url)), false, ".dev.vars must never be committed");
});

test("committed vars failures never attach credential values to test diagnostics", () => {
  const sentinel = "synthetic-credential-diagnostic-sentinel";
  for (const vars of [
    { REPORT_ATTESTATION: "required", INNOCENT_NAME: sentinel },
    { REPORT_ATTESTATION: "required", API_KEY: sentinel },
    { REPORT_ATTESTATION: sentinel },
  ]) {
    assert.throws(() => assertCommittedVars("production", vars), (error: any) => {
      assert.equal(String(error).includes(sentinel), false);
      assert.equal(JSON.stringify(error).includes(sentinel), false);
      return true;
    });
  }
});

test("remote-like environments require App Attest, and fail closed until a maintainer configures it (Issue #37)", () => {
  // Local accepts unattested schema-1 reports so the endpoint is testable. A deployed environment
  // must never accept an unattested report: it commits REPORT_ATTESTATION=required, and because the
  // App ID (App ID prefix + bundle ID), environment and accepted bundle versions are deployment
  // configuration that is never committed, the committed shape alone accepts nothing at all.
  const expected: Record<string, "disabled" | "unsupported"> = {
    "<top level>": "disabled",
    staging: "unsupported",
    production: "unsupported",
  };
  for (const [name, env] of environments) {
    const vars = env.vars ?? {};
    assert.equal("REPORT_APP_ATTEST_APP_ID" in vars, false, `${name}: the App ID carries the App ID prefix (usually the Team ID) and is set per deployment, not committed`);
    assert.equal("REPORT_APP_ATTEST_ENVIRONMENT" in vars, false, `${name}: the App Attest environment is set per deployment`);
    assert.equal("REPORT_APP_ATTEST_BUNDLE_VERSIONS" in vars, false, `${name}: accepted build versions are set per deployment`);
    assert.equal(attestationConfig(vars).kind, expected[name], `${name}: attestation policy`);
    // The advertised availability follows from the same derivation the Worker uses.
    assert.equal(configBody(vars).reports.available, expected[name] === "disabled", `${name}: /v1/config reports.available`);
  }
  assert.equal((config.env.staging.vars ?? {}).REPORT_ATTESTATION === "required", true);
  assert.equal((config.env.production.vars ?? {}).REPORT_ATTESTATION === "required", true);
  for (const name of ["staging", "production"]) {
    const vars = config.env[name].vars ?? {};
    assert.equal(vars.REPORT_REGISTRATION, "paused", `${name}: registration stays paused`);
    assert.equal("REPORT_REGISTRATION_MAX_PER_HOUR" in vars, false, `${name}: no guessed global threshold`);
    assert.equal("REPORT_REGISTRATION_MAX_PER_DAY" in vars, false, `${name}: no guessed global threshold`);
  }

  // Once a maintainer supplies the three deployment values, the same committed vars enforce App Attest.
  const configured = {
    ...config.env.production.vars,
    REPORT_APP_ATTEST_APP_ID: "ABCDE12345.com.example.mannerpath",
    REPORT_APP_ATTEST_ENVIRONMENT: "production",
    REPORT_APP_ATTEST_BUNDLE_VERSIONS: "41",
    REPORT_SUBMITTER_PEPPER: "x".repeat(32),
  };
  assert.equal(attestationConfig(configured).kind, "appAttest");
  assert.equal(configBody(configured).reports.attestation, "appAttest");
});

test("automatic invocation logs, which persist request URLs, are disabled everywhere", () => {
  for (const [name, env] of environments) {
    assert.equal(env.observability?.enabled, true, `${name}: observability`);
    // A Fetch invocation log records the request URL, and a tile path is the z14 cell the user was
    // looking at. Sampling would keep a smaller location history, not none, so it is not the control.
    assert.equal(env.observability.logs?.invocation_logs, false, `${name}: invocation logs must be off`);
    assert.equal("head_sampling_rate" in env.observability, false, `${name}: sampling is not the privacy control`);
  }
});

test("every environment has its own raw-artifact R2 bucket, and none commits a cron schedule", () => {
  const buckets = environments.map(([name, env]) => {
    const r2 = env.r2_buckets;
    assert.equal(Array.isArray(r2) && r2.length === 1, true, `${name}: one R2 binding`);
    assert.equal(r2[0].binding, "RAW_ARTIFACTS", `${name}: R2 binding name`);
    assert.deepEqual(Object.keys(r2[0]).sort(), ["binding", "bucket_name"], `${name}: no jurisdiction, preview or credential keys`);
    // Source checks only fetch, fingerprint and retain, but a schedule is still a maintainer's action.
    assert.deepEqual(env.triggers, { crons: [] }, `${name}: no committed cron schedule`);
    return r2[0].bucket_name;
  });
  assert.deepEqual(buckets, ["mannerpath-raw-artifacts", "mannerpath-raw-artifacts-staging", "mannerpath-raw-artifacts-production"]);
});

// Retention activation is a separate reviewed operational change, never implied by shipping code.
test("report retention remains off and no maintenance cron is committed", () => {
  for (const [name, env] of environments) {
    assert.equal(env.vars?.REPORT_RETENTION === undefined || env.vars?.REPORT_RETENTION === "off", true, `${name}: retention automation is not activated`);
    assert.equal("REPORT_RETENTION_CRON" in (env.vars ?? {}), false, `${name}: maintenance schedule needs separate review`);
    assert.deepEqual(env.triggers?.crons, [], `${name}: no activated Cron`);
  }
});
