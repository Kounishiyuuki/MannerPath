// reports:publish — one maintainer command from "accepted in the admin tool" to "a verified GREEN import plan"
// (ADR-0025, docs/release/ONE_COMMAND_PUBLISH.md). It chains the existing guarded steps and adds no new rule:
//
//   preflight     the report store says what it is; the snapshot and the work directory are outside the repository
//   pending       accepted new places not yet archived in the snapshot (read only)
//   rebuild       ID-preserving rebuild of the snapshot + publish-accepted on it   (--apply only; writes REPORTS_DB)
//   bundle        promotion v4 build -> verify -> apply-local rehearsal
//   check         every live entry kept, each new spot listed, held spots absent
//   plan          prepare-import -> verify-import-plan
//
// --dry-run runs everything except publish-accepted, so it proves that the snapshot rebuilds and exports cleanly and
// says how many places --apply would add. --apply needs --expect-added with that number.
//
// Re-running is safe. audit.json in the work directory records each finished step with its digests. A re-run with the
// same snapshot resumes after the last finished step, after re-checking the files that step left. The rebuild is never
// repeated once it has finished: new spots get fresh IDs, and the reviewed bundle must be the one imported. A failed
// step records its error and leaves the earlier steps as they were.
//
// The GREEN import and switch are not part of this command. They stay the maintainer's separate production step
// (docs/release/ID_PRESERVING_PROMOTION_RUNBOOK.md), and the command ends by printing them with the digests.
// Remote REPORTS_DB is reached only through the maintainer's own Wrangler login, from an interactive terminal, with
// the typed production confirmation (src/reports/moderation-target.ts). No token is read or written here.
//
//   npm run reports:publish -- --snapshot <dir>/live.sqlite --work <dir>/publish-<date> --decided-by <name> --dry-run \
//       --remote --env production --database-id <uuid> --confirm-production mannerpath-production-reports
//   npm run reports:publish -- ... --apply --expect-added <n from the dry run>
import { existsSync, mkdirSync, readFileSync, readdirSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { createInterface } from "node:readline/promises";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";
import { type Db, sha256Hex } from "../src/db.ts";
import { COMMUNITY_SOURCE_ID } from "../src/pipeline/community-adapter.ts";
import { acceptedNewSpots, publishAcceptedNewSpots } from "../src/pipeline/publish-accepted.ts";
import { type OperatorHoldReason, type OperatorLiftBasis, holdCommunitySpot, liftCommunitySpotHold } from "../src/pipeline/operator-hold.ts";
import { readPublishedTiles } from "../src/tiles/parts.ts";
import { applyMigration, migrationFiles, SqliteD1 } from "../test/support/sqlite-d1.ts";
import { DUPLICATE_RADIUS_M, buildIdPreservingInput } from "./promotion-id-preserving.ts";
import { effectiveCorrection } from "../src/reports/corrections.ts";
import { checkNewSpotProposal } from "../src/reports/review.ts";
import { distanceMetres } from "../src/pipeline/cross-source.ts";
import { applyPromotionV4 } from "./promotion-v4-apply.ts";
import { exportPromotionV4 } from "./promotion-v4-export.ts";
import { prepareV4ImportPlan, verifyV4ImportPlan } from "./promotion-v4-import-plan.ts";
import { verifyPromotionV4 } from "./promotion-v4-verify.ts";
import { assertReportStore } from "./remote-report-store.ts";

export class PublishRefused extends Error {}
const refuse = (m: string): never => { throw new PublishRefused(`reports:publish refused: ${m}`); };

/** One run takes at most this many accepted reports, the same bound for the preview and the apply. */
const BATCH = 50;
const STEPS = ["preflight", "pending", "rebuild", "bundle", "check", "plan"] as const;
type Step = typeof STEPS[number];

/** No report ID, note, name or submitter material: digests, counts and public spot IDs only. */
export interface PublishAudit {
  version: "reports-publish.v1";
  mode: "dry-run" | "apply";
  snapshotSha256: string;
  request: { store: string; holdsOnly: boolean; scrub: string[]; decidedBy: string; expectAdded: number | null; holds: unknown[]; lifts: unknown[] };
  pending?: number;
  /** Accepted places beyond this run's batch; the next snapshot after the import picks them up. */
  remaining?: number;
  /** Accepted places left out because they would duplicate a listed spot or another place of the batch. */
  skippedDuplicates?: number;
  /** Accepted places the proposal checks would refuse (e.g. unknown spot type); left out, nothing written. */
  refusedByProposal?: number;
  steps: Partial<Record<Step, { at: string; [k: string]: unknown }>>;
  failed?: { step: Step; at: string; error: string };
}

export interface PublishOptions {
  reports: Db;
  snapshot: string;
  work: string;
  decidedBy: string;
  /** Which report store this is ("local", or "<env>:<database id>"); a work directory is bound to one. */
  store: string;
  mode: "dry-run" | "apply";
  expectAdded?: number;
  /** Operator holds (report terms §8) and reviewed lifts of published community spots, run on the rebuilt database. */
  /** Run only the holds and lifts: no accepted report is published (an urgent removal never waits for the queue). */
  holdsOnly?: boolean;
  /** ADR-0025 §PII: spots already held for personal information whose archived content this run removes. */
  scrub?: string[];
  holds?: { spotId: string; reason: OperatorHoldReason; operationId: string }[];
  lifts?: { spotId: string; operationId: string; basis: OperatorLiftBasis }[];
  now: Date;
  /** Asked once, right before the first write to REPORTS_DB (remote runs). Resolves false to stop. */
  confirm?: (pending: number) => Promise<boolean>;
  log?: (line: string) => void;
}

const REPO_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
const inside = (path: string, root: string) => { const p = resolve(path); return p === root || p.startsWith(`${root}/`); };
const fileSha = async (path: string) => sha256Hex(new Uint8Array(readFileSync(path)));

function migratedFile(path: string): DatabaseSync {
  const db = new DatabaseSync(path);
  db.exec("PRAGMA foreign_keys=ON;");
  for (const file of migrationFiles()) applyMigration(db, readFileSync(new URL(`../migrations/${file}`, import.meta.url), "utf8"));
  return db;
}

async function publishedEntries(path: string): Promise<Map<string, string>> {
  const raw = new DatabaseSync(path, { readOnly: true });
  try {
    return new Map((await readPublishedTiles(new SqliteD1(raw))).flatMap((t) => t.spots.map((s) => [s.id, JSON.stringify({ tile: t.tile, spot: s })] as const)));
  } finally { raw.close(); }
}

export async function runReportsPublish(o: PublishOptions): Promise<PublishAudit> {
  const log = o.log ?? ((l: string) => console.error(l));
  if (!existsSync(o.snapshot)) refuse(`snapshot ${o.snapshot} does not exist`);
  const repo = existsSync(REPO_ROOT) ? realpathSync(REPO_ROOT) : REPO_ROOT;
  for (const [what, path] of [["snapshot", o.snapshot], ["work directory", o.work]] as const) {
    if (inside(existsSync(path) ? realpathSync(path) : resolve(path), repo)) refuse(`the ${what} must be outside the repository`);
  }
  if (o.mode === "dry-run" && ((o.holds?.length ?? 0) + (o.lifts?.length ?? 0)) > 0) refuse("--hold and --lift run only with --apply");
  if (o.mode === "apply" && (o.expectAdded === undefined || !Number.isSafeInteger(o.expectAdded) || o.expectAdded < 0)) {
    refuse("--apply needs --expect-added <the count from the dry run>");
  }
  const auditPath = join(o.work, "audit.json");
  // The command deletes and rewrites files only in a work directory it created: new, empty, or holding its own audit.
  if (existsSync(o.work) && !existsSync(auditPath) && readdirSync(o.work).length > 0) refuse("--work must be a new or empty directory");
  mkdirSync(o.work, { recursive: true });
  // Resolved after creation, so a symlinked parent that leads into the checkout is caught before anything is written.
  if (inside(realpathSync(o.work), repo)) refuse("the work directory must be outside the repository");
  const snapshotSha256 = await fileSha(o.snapshot);
  // What was asked: a resumed run must ask the same, or it would silently skip a new hold or a changed count.
  if (o.holdsOnly && (o.mode !== "apply" || ((o.holds?.length ?? 0) + (o.lifts?.length ?? 0) + (o.scrub?.length ?? 0)) === 0 || o.expectAdded !== 0)) {
    refuse("--holds-only needs --apply, --expect-added 0 and at least one --hold, --lift or --scrub");
  }
  if ((o.scrub?.length ?? 0) > 0 && !o.holdsOnly) refuse("--scrub runs only with --holds-only (no publication in the same run)");
  // A lifted spot returns where the batch preview cannot see it (held spots are not listed): never in the same run.
  if ((o.lifts?.length ?? 0) > 0 && !o.holdsOnly) refuse("--lift runs only with --holds-only (no publication in the same run)");
  const request = { store: o.store, holdsOnly: o.holdsOnly ?? false, scrub: o.scrub ?? [], decidedBy: o.decidedBy, expectAdded: o.expectAdded ?? null, holds: o.holds ?? [], lifts: o.lifts ?? [] };
  let audit: PublishAudit = { version: "reports-publish.v1", mode: o.mode, snapshotSha256, request, steps: {} };
  if (existsSync(auditPath)) {
    const previous = JSON.parse(readFileSync(auditPath, "utf8")) as PublishAudit;
    if (previous.snapshotSha256 !== snapshotSha256) refuse("this work directory belongs to another snapshot; use a new --work");
    if (previous.mode !== o.mode) refuse(`this work directory holds a ${previous.mode} run; use a new --work`);
    if (JSON.stringify(previous.request) !== JSON.stringify(request)) refuse("this work directory holds a run with other options (count, holds, lifts or operator); use a new --work");
    audit = { ...previous, failed: undefined };
  }
  const save = () => writeFileSync(auditPath, `${JSON.stringify(audit, null, 2)}\n`);
  const at = () => new Date().toISOString();
  const files = {
    input: join(o.work, o.mode === "apply" ? "input.sqlite" : "dry-input.sqlite"),
    bundle: join(o.work, "bundle"), green: join(o.work, "green-rehearsal.sqlite"), plan: join(o.work, "plan"),
  };

  const run = async (step: Step, body: () => Promise<Record<string, unknown>>) => {
    if (audit.steps[step]) { log(`${step}: done earlier, kept`); return; }
    try {
      audit.steps[step] = { at: at(), ...(await body()) };
      log(`${step}: done`);
      save();
    } catch (e) {
      // The terminal shows the full message; the kept audit never names a report.
      audit.failed = { step, at: at(), error: (e as Error).message.replace(/rp_[0-9A-HJKMNP-TV-Z]{26}/g, "rp_<redacted>") };
      save();
      throw e;
    }
  };

  // Files a finished step left must still be what it recorded, or the run stops before using them.
  if (audit.steps.rebuild && (!existsSync(files.input) || await fileSha(files.input) !== audit.steps.rebuild.outputSha256)) {
    refuse("the rebuilt input changed or disappeared since it was recorded; start again with a new --work and a new snapshot");
  }

  await run("preflight", async () => {
    await assertReportStore(o.reports);
    return { snapshotSha256 };
  });

  // Until the rebuild has finished, the queue is read again on every run, so a confirmation never covers a stale count.
  if (!audit.steps.rebuild) delete audit.steps.pending;
  // The reports this run confirmed, held in memory only (never in the audit). publish-accepted takes no others.
  let batch = new Map<string, string | null>();
  await run("pending", async () => {
    const snap = new DatabaseSync(o.snapshot, { readOnly: true });
    try {
      // A place is a review: reports already under one review (communityVerified) count once; unreviewed ones each.
      // The batch is the first BATCH reports, exactly the ones publish-accepted takes with the same limit.
      const places = (rows: { review_id: string | null; report_id: string }[]) => new Set(rows.map((r) => r.review_id ?? `report:${r.report_id}`)).size;
      const candidates = o.holdsOnly ? [] : await acceptedNewSpots(o.reports, new SqliteD1(snap), BATCH);
      // A place within 25 m of a listed spot or of an earlier place in the batch is left out before any write: once
      // exported, a report cannot go back, and a duplicate would stop every later run. It waits for the operator.
      const listed = [...(await publishedEntries(o.snapshot)).values()].map((e) => JSON.parse(e).spot as { latitude: number; longitude: number });
      const taken: { latitude: number; longitude: number }[] = [];
      const seen = new Set<string>();
      const rows: typeof candidates = [];
      let duplicates = 0, refusedByProposal = 0;
      // The terminal lists every place and its fate; the audit keeps only the counts (no report ID, name or pin).
      const listing: string[] = [];
      for (const r of candidates) {
        const place = r.review_id ?? `report:${r.report_id}`;
        if (seen.has(place)) { if (rows.some((x) => (x.review_id ?? `report:${x.report_id}`) === place)) rows.push(r); continue; }
        seen.add(place);
        // What the export will publish: a review's adopted report (location_report_id), else the report itself.
        const adopted = r.review_id === null ? r.report_id
          : (await o.reports.prepare("SELECT location_report_id FROM report_reviews WHERE review_id = ?").bind(r.review_id).first<{ location_report_id: string | null }>())?.location_report_id ?? r.report_id;
        const corrected = await effectiveCorrection(o.reports, adopted);
        const proposed = await o.reports.prepare("SELECT proposed_latitude AS latitude, proposed_longitude AS longitude FROM reports WHERE report_id = ?")
          .bind(adopted).first<{ latitude: number | null; longitude: number | null }>();
        const pin = corrected?.latitude != null ? { latitude: corrected.latitude, longitude: corrected.longitude! } : proposed?.latitude != null ? { latitude: proposed.latitude, longitude: proposed.longitude! } : null;
        const name = corrected?.displayName ?? "(no reviewed name)";
        const where = pin ? `${pin.latitude.toFixed(5)},${pin.longitude.toFixed(5)}` : "(no pin)";
        if (pin && [...listed, ...taken].some((p) => distanceMetres(p, pin) < DUPLICATE_RADIUS_M)) {
          duplicates++; listing.push(`  left out   ${r.report_id}  ${name}  ${where}  within ${DUPLICATE_RADIUS_M} m of a listed spot or of another place in this batch`);
          continue;
        }
        // An unreviewed report gets the same checks the proposal will run, read only, so no refusal comes after a write.
        if (r.review_id === null) {
          const refusal = await checkNewSpotProposal(o.reports, { reportIds: [r.report_id], locationReportId: r.report_id, tier: "communityReported", now: o.now });
          if (refusal !== null) { refusedByProposal++; listing.push(`  left out   ${r.report_id}  ${name}  ${where}  ${refusal}`); continue; }
        }
        if (pin) taken.push(pin);
        listing.push(`  publish    ${r.report_id}  ${name}  ${where}`);
        rows.push(r);
      }
      batch = new Map(rows.map((r) => [r.report_id, r.review_id]));
      audit.skippedDuplicates = duplicates;
      audit.refusedByProposal = refusedByProposal;
      if (listing.length) log(["accepted places in this batch:", ...listing].join("\n"));
      const pending = places(rows);
      const all = o.holdsOnly ? 0 : places(await acceptedNewSpots(o.reports, new SqliteD1(snap), 1000));
      audit.pending = pending;
      audit.remaining = Math.max(all - pending, 0);
      return { pending, remaining: audit.remaining };
    } finally { snap.close(); }
  });
  const pending = audit.pending ?? 0;
  if (o.mode === "apply" && !audit.steps.rebuild && pending !== o.expectAdded) {
    refuse(`${pending} accepted place(s) are pending now, but --expect-added is ${o.expectAdded}; run --dry-run again`);
  }

  await run("rebuild", async () => {
    if (o.mode === "apply" && o.confirm && !(await o.confirm(pending))) refuse("not confirmed; nothing was written");
    const report = await buildIdPreservingInput(o.snapshot, files.input, [], {
      ...((o.scrub?.length ?? 0) > 0 ? { scrub: { spotIds: o.scrub!, scrubbedBy: o.decidedBy } } : {}),
      now: o.now.toISOString().slice(0, 19) + "Z",
      community: async (db) => {
        if (o.mode === "dry-run") return { added: [], held: [], lifted: [] };
        const out = o.holdsOnly ? [] : await publishAcceptedNewSpots(o.reports, db, { decidedBy: o.decidedBy, now: o.now, limit: BATCH, onlyReportIds: batch });
        const refused = out.filter((r) => r.status === "refused");
        if (refused.length) refuse(`${refused.length} place(s) were refused (${refused.map((r) => r.status === "refused" ? `${r.step}: ${r.reason}` : "").join("; ")})`);
        const added = out.flatMap((r) => (r.status === "applied" && r.spotId ? [r.spotId] : []));
        if (added.length !== o.expectAdded) refuse(`expected ${o.expectAdded} new place(s), got ${added.length}`);
        for (const h of o.holds ?? []) {
          const r = await holdCommunitySpot(db, { ...h, heldBy: o.decidedBy, now: o.now });
          if (r.status !== "held") refuse(`hold ${h.operationId} on ${h.spotId} was ${r.status}`);
        }
        for (const l of o.lifts ?? []) {
          const r = await liftCommunitySpotHold(db, { ...l, liftedBy: o.decidedBy, now: o.now });
          if (r.status !== "lifted") refuse(`lift ${l.operationId} on ${l.spotId} was ${r.status}`);
        }
        return { added, held: (o.holds ?? []).map((h) => h.spotId), lifted: (o.lifts ?? []).map((l) => l.spotId) };
      },
    });
    return { outputSha256: report.outputSha256, publishedSpots: report.publishedSpots, rebuiltCommunitySpots: report.rebuiltCommunitySpots,
      heldCommunitySpots: report.heldCommunitySpots.length, addedSpotIds: report.community?.added ?? [],
      heldSpotIds: report.community?.held ?? [], liftedSpotIds: report.community?.lifted ?? [], scrubbedSpotIds: report.scrubbedCommunitySpots };
  });

  await run("bundle", async () => {
    rmSync(files.bundle, { recursive: true, force: true });
    rmSync(files.green, { force: true });
    const pipeline = new DatabaseSync(files.input, { readOnly: true });
    let digest: string;
    try { digest = (await exportPromotionV4(pipeline, files.bundle, { chunkBytes: 4_000_000 })).wholeBundleSha256; } finally { pipeline.close(); }
    await verifyPromotionV4(files.bundle, digest);
    const green = migratedFile(files.green);
    try {
      const applied = await applyPromotionV4(green, files.bundle, digest);
      if (applied.status !== "completed") refuse(`apply-local rehearsal stopped (${applied.status})`);
    } finally { green.close(); }
    return { wholeBundleSha256: digest, rehearsalSha256: await fileSha(files.green) };
  });

  const rehearsalIntact = async () => {
    if (!existsSync(files.green) || await fileSha(files.green) !== audit.steps.bundle?.rehearsalSha256) refuse("the apply-local rehearsal changed or disappeared since it was recorded; use a new --work");
  };
  await run("check", async () => {
    await rehearsalIntact();
    const live = await publishedEntries(o.snapshot), rehearsal = await publishedEntries(files.green);
    const added = (audit.steps.rebuild?.addedSpotIds ?? []) as string[];
    const snap = new DatabaseSync(o.snapshot, { readOnly: true });
    let held: Set<string>;
    try {
      held = new Set((snap.prepare("SELECT spot_id FROM community_publication_archive WHERE hold_operation_id IS NOT NULL").all() as { spot_id: string }[]).map((r) => r.spot_id));
    } finally { snap.close(); }
    const newlyHeld = (audit.steps.rebuild?.heldSpotIds ?? []) as string[], lifted = (audit.steps.rebuild?.liftedSpotIds ?? []) as string[];
    for (const id of newlyHeld) held.add(id);
    for (const id of lifted) { held.delete(id); if (!rehearsal.has(id)) refuse(`lifted spot ${id} is not listed`); }
    for (const [id, entry] of live) if (!newlyHeld.includes(id) && rehearsal.get(id) !== entry) refuse(`live spot ${id} is not listed unchanged in the rehearsal`);
    for (const id of added) {
      const entry = rehearsal.get(id);
      if (!entry || !JSON.parse(entry).spot.sourceIds.includes(COMMUNITY_SOURCE_ID)) refuse(`new place ${id} is not listed as a community spot`);
    }
    for (const id of held) if (rehearsal.has(id)) refuse(`held spot ${id} is listed`);
    const expected = live.size + added.length - newlyHeld.length + lifted.length;
    if (rehearsal.size !== expected) refuse(`the rehearsal lists ${rehearsal.size} spots, expected ${expected}`);
    return { liveSpots: live.size, listedSpots: rehearsal.size, newPlaces: added.length, newlyHeld: newlyHeld.length, lifted: lifted.length, heldSpots: held.size };
  });

  await run("plan", async () => {
    const digest = String(audit.steps.bundle!.wholeBundleSha256);
    rmSync(files.plan, { recursive: true, force: true });
    const plan = await prepareV4ImportPlan(files.bundle, digest, files.plan);
    await verifyV4ImportPlan(files.plan, plan.wholePlanSha256, digest);
    return { wholePlanSha256: plan.wholePlanSha256, files: plan.files.length };
  });

  // Whatever was resumed, the artifacts the maintainer will import are re-verified against their recorded digests now.
  await rehearsalIntact();
  await verifyPromotionV4(files.bundle, String(audit.steps.bundle!.wholeBundleSha256));
  await verifyV4ImportPlan(files.plan, String(audit.steps.plan!.wholePlanSha256), String(audit.steps.bundle!.wholeBundleSha256));
  if (audit.remaining) log(`${audit.remaining} more accepted place(s) wait for the next run, after this one is imported.`);
  log(o.mode === "dry-run"
    ? `dry run complete: ${pending} place(s) would be added. Next: the same command with --apply --expect-added ${pending} and a new --work.`
    : `ready for the maintainer's GREEN import (ID_PRESERVING_PROMOTION_RUNBOOK.md): bundle ${files.bundle}, digest ${audit.steps.bundle!.wholeBundleSha256}, plan ${files.plan}, plan digest ${audit.steps.plan!.wholePlanSha256}.`);
  return audit;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const own = new Map<string, string | true>();
  const holds: string[][] = [], lifts: string[][] = [], scrub: string[] = [];
  const targetArgs: string[] = [];
  const argv = process.argv.slice(2);
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--dry-run" || a === "--apply" || a === "--holds-only") own.set(a.slice(2), true);
    else if (a === "--scrub") {
      const v = argv[++i];
      if (!v || v.startsWith("--")) throw new Error("--scrub needs <spotId> (held for personalInformation)");
      scrub.push(v);
    } else if (a === "--hold" || a === "--lift") {
      const v = argv[++i];
      if (!v || v.split(":").length !== 3) throw new Error(`${a} needs ${a === "--hold" ? "<spotId>:<reason>:<operationId>" : "<spotId>:<operationId of the hold>:<basis>"}`);
      (a === "--hold" ? holds : lifts).push(v.split(":"));
    }
    else if (["--snapshot", "--work", "--decided-by", "--expect-added"].includes(a)) {
      const v = argv[++i];
      if (!v || v.startsWith("--")) throw new Error(`${a} needs a value`);
      own.set(a.slice(2), v);
    } else targetArgs.push(a);
  }
  if (own.has("dry-run") === own.has("apply")) throw new Error("pass exactly one of --dry-run or --apply");
  for (const k of ["snapshot", "work", "decided-by"]) if (typeof own.get(k) !== "string") throw new Error(`--${k} is required`);
  const { moderationTarget, targetBanner } = await import("../src/reports/moderation-target.ts");
  const { parseJsonc } = await import("./disposable-env.ts");
  const interactive = process.stdin.isTTY === true && process.stdout.isTTY === true;
  const committed = targetArgs.includes("--remote") ? parseJsonc(readFileSync(new URL("../wrangler.jsonc", import.meta.url), "utf8")) : undefined;
  const parsed = moderationTarget(targetArgs, { interactive, ci: Boolean(process.env.CI) }, committed);
  if (!parsed.ok) { console.error(`refused: ${parsed.error}`); process.exit(2); }
  if (parsed.rest.length) { console.error(`refused: unexpected argument ${parsed.rest[0]}`); process.exit(2); }
  console.error(targetBanner(parsed.target));
  const { getPlatformProxy } = await import("wrangler");
  const { remoteReportStore } = await import("./remote-report-store.ts");
  const local = parsed.target.kind === "local" ? await getPlatformProxy<{ REPORTS_DB: Db }>({ remoteBindings: false }) : null;
  const remote = parsed.target.kind === "remote" ? await remoteReportStore(parsed.target) : null;
  const ask = async (pending: number) => {
    if (!remote) return true;
    const rl = createInterface({ input: process.stdin, output: process.stdout });
    try { return (await rl.question(`Type "publish ${pending}" to write ${pending} place(s) through ${parsed.target.kind === "remote" ? parsed.target.databaseName : ""}: `)) === `publish ${pending}`; }
    finally { rl.close(); }
  };
  try {
    const audit = await runReportsPublish({
      reports: (remote?.proxy.env ?? local!.env).REPORTS_DB, snapshot: String(own.get("snapshot")), work: String(own.get("work")),
      decidedBy: String(own.get("decided-by")),
      store: parsed.target.kind === "remote" ? `${parsed.target.environment}:${parsed.target.databaseId}` : "local", mode: own.has("apply") ? "apply" : "dry-run",
      expectAdded: own.has("expect-added") ? Number(own.get("expect-added")) : undefined, now: new Date(), confirm: ask,
      holdsOnly: own.has("holds-only"), scrub,
      holds: holds.map(([spotId, reason, operationId]) => ({ spotId, reason: reason as OperatorHoldReason, operationId })),
      lifts: lifts.map(([spotId, operationId, basis]) => ({ spotId, operationId, basis: basis as OperatorLiftBasis })),
    });
    console.log(JSON.stringify(audit, null, 2));
  } catch (e) {
    console.error((e as Error).message);
    process.exitCode = 1;
  } finally {
    await local?.dispose();
    if (remote) { await remote.proxy.dispose(); rmSync(remote.dir, { recursive: true, force: true }); }
  }
}
