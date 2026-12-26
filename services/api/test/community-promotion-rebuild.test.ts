// ADR-0025 regression: a reported new place travels the whole production path, and every later ID-preserving rebuild
// keeps it. Each step is checked:
//   report -> independent check -> correction -> acceptance -> canonical apply -> promotion -> tiles
//   -> ordinary source update -> spot kept -> hold -> rebuild -> still held -> lift -> published again
//   -> 90-day minimization -> listing kept.
// SYNTHETIC only: local SQLite files standing in for production GREENs. Nothing remote.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { exportPromotionV4 } from "../scripts/promotion-v4-export.ts";
import { applyPromotionV4 } from "../scripts/promotion-v4-apply.ts";
import { LIVE_SOURCES, buildIdPreservingInput } from "../scripts/promotion-id-preserving.ts";
import { sha256Hex } from "../src/db.ts";
import { KKR_KANAZAWA_SOURCE_ID } from "../src/pipeline/kkr-kanazawa-adapter.ts";
import { COMMUNITY_SOURCE_ID } from "../src/pipeline/community-adapter.ts";
import { holdCommunitySpot, liftCommunitySpotHold } from "../src/pipeline/operator-hold.ts";
import { publishAcceptedNewSpots } from "../src/pipeline/publish-accepted.ts";
import { archiveAppliedApplication } from "../src/pipeline/community-archive.ts";
import { importCommunityArtifact } from "../src/pipeline/community-artifact.ts";
import { applyCommunityApplication } from "../src/pipeline/community-reconciliation.ts";
import { setReconciliationState } from "../src/reports/moderation.ts";
import { checkNewSpotProposal, exportReview, proposeNewSpotReview } from "../src/reports/review.ts";
import { ingestRelease } from "../src/pipeline/ingest.ts";
import { recordReviewedAnchors } from "../src/pipeline/area-anchor.ts";
import { ensureReviewedSource } from "../src/pipeline/registry.ts";
import { resolveFirstRelease } from "../src/pipeline/resolve.ts";
import { applyAdminCorrection, applyAdminDecision, getAdminReport, recordIndependentEvidence } from "../src/reports/admin-review.ts";
import { createReport } from "../src/reports/create.ts";
import { applyReportRetention } from "../src/reports/retention.ts";
import { CURRENT_REPORT_TERMS } from "../src/reports/terms.ts";
import { readPublishedTiles } from "../src/tiles/parts.ts";
import { publishTiles } from "../src/tiles/publish.ts";
import { NOW } from "./support/fixture.ts";
import { SqliteD1, applyMigration, migratedSqlite, migrationFiles, reportsD1 } from "./support/sqlite-d1.ts";

const dir = mkdtempSync(join(tmpdir(), "mp-community-rebuild-"));
const RECEIVED = new Date("2026-11-10T03:00:00Z");
const DECIDED = new Date("2026-11-11T03:00:00Z");
const PIN = { latitude: 38.26001, longitude: 140.88201 };       // Sendai: no fixture source within 25 m
const REVIEWED = { latitude: 38.26012, longitude: 140.88215 };
const REVIEWED_NAME = "仙台駅東口 指定喫煙所";
const PRIVATE = ["PRIVATE-NOTE-7731", "申請者の入力名 PRIVATE-NAME", "8f1c4d2e-0a3b-4c5d-8e9f-0a1b2c3d4e5f", "c".repeat(64)];
const at = (iso: string) => iso;

function migratedFile(path: string): DatabaseSync {
  const db = new DatabaseSync(path);
  db.exec("PRAGMA foreign_keys=ON;");
  for (const file of migrationFiles()) applyMigration(db, readFileSync(new URL(`../migrations/${file}`, import.meta.url), "utf8"));
  return db;
}

/** v4 build + apply-local into a fresh GREEN file: what production holds after a promotion. Returns the bundle text. */
async function promote(pipelinePath: string, greenPath: string): Promise<string> {
  const bundle = join(dir, `bundle-${Math.random().toString(36).slice(2)}`);
  const pipeline = new DatabaseSync(pipelinePath, { readOnly: true });
  let digest: string;
  try { digest = (await exportPromotionV4(pipeline, bundle, { chunkBytes: 4_000_000 })).wholeBundleSha256; } finally { pipeline.close(); }
  const target = migratedFile(greenPath);
  try { assert.equal((await applyPromotionV4(target, bundle, digest)).status, "completed"); } finally { target.close(); }
  return readdirSync(bundle).map((f) => readFileSync(join(bundle, f), "utf8")).join("\n");
}

async function entries(path: string): Promise<Map<string, string>> {
  const raw = new DatabaseSync(path, { readOnly: true });
  try {
    return new Map((await readPublishedTiles(new SqliteD1(raw))).flatMap((t) => t.spots.map((s) => [s.id, JSON.stringify({ tile: t.tile, spot: s })] as const)));
  } finally { raw.close(); }
}
function rows(path: string, sql: string): Record<string, unknown>[] {
  const db = new DatabaseSync(path, { readOnly: true });
  try { return (db.prepare(sql).all() as Record<string, unknown>[]).map((r) => ({ ...r })); } finally { db.close(); }
}

test.after(() => rmSync(dir, { recursive: true, force: true }));

/** A new-place report through the admin path: independent check, operator correction, acceptance. */
async function acceptedReport(reports: SqliteD1, pin: { latitude: number; longitude: number }, reviewed: { latitude: number; longitude: number }, name: string,
  submitterHash = PRIVATE[3]): Promise<string> {
  const { reportId } = await createReport(reports, {
    schemaVersion: 1, type: "missing", installId: PRIVATE[2], proposedLocation: pin, note: PRIVATE[0],
    acceptedTermsVersion: CURRENT_REPORT_TERMS.version, claim: { spotType: "ashtray", accessType: "unknown", hostName: PRIVATE[1] },
  } as any, { now: RECEIVED, attestationStatus: "verified", submitterHash });
  const version = async () => (await getAdminReport(reports, reportId, DECIDED)).version;
  await recordIndependentEvidence(reports, { reportId, basis: "officialSource", sourceUrl: "https://www.city.sendai.jp/", checkedOn: "2026-11-11",
    expectedVersion: await version(), operationId: crypto.randomUUID(), decidedBy: "operator", placeConfirmed: true }, DECIDED);
  await applyAdminCorrection(reports, { reportId, expectedVersion: await version(), operationId: crypto.randomUUID(), decidedBy: "operator",
    displayName: name, latitude: reviewed.latitude, longitude: reviewed.longitude,
    claims: { spotType: "designatedOutdoorArea", spotSubtype: null, accessType: "public", accessDetail: null, hostType: "station",
      environment: "outdoor", supportsPaper: "yes", supportsHeated: "unknown" } }, DECIDED);
  await applyAdminDecision(reports, { reportId, state: "accepted", reason: "confirmed", expectedVersion: await version(),
    operationId: crypto.randomUUID(), privacyChecked: true, decidedBy: "operator" }, DECIDED);
  return reportId;
}

/** The live GREEN before any community spot: the six production sources under random IDs, built once. */
let liveGreen: Promise<string> | undefined;
function liveSnapshot(): Promise<string> {
  return liveGreen ??= (async () => {
    const live = join(dir, "green-0.sqlite");
    const raw = migratedSqlite();
    const db = new SqliteD1(raw);
    for (const { adapter, release, fixture } of Object.values(LIVE_SOURCES)) {
      await ensureReviewedSource(db, adapter.registry.sourceId, NOW);
      const bytes = new Uint8Array(readFileSync(new URL(fixture, new URL("../scripts/", import.meta.url))));
      const ingest = await ingestRelease(db, adapter, bytes, release);
      await recordReviewedAnchors(db, adapter, await sha256Hex(bytes), NOW);
      assert.equal((await resolveFirstRelease(db, adapter, ingest.releaseId, { now: NOW })).status, "resolved");
    }
    await publishTiles(db, { now: NOW });
    const path = join(dir, "pipeline-0.sqlite");
    raw.exec(`VACUUM INTO '${path}'`);
    raw.close();
    await promote(path, live);
    return live;
  })();
}

test("a reviewed new place survives every rebuild: promotion, source update, hold, rebuild, lift and minimization", async () => {
  const live = await liveSnapshot();
  const official = await entries(live);
  assert.ok(official.size > 500);

  // ---- REPORTS_DB: report, independent check, operator correction, acceptance -------------------------------------
  const reports = reportsD1();
  const reportId = await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);

  // An unaccepted report next to it never reaches the listing.
  await createReport(reports, { schemaVersion: 1, type: "missing", installId: PRIVATE[2], proposedLocation: { latitude: 38.3, longitude: 140.9 },
    acceptedTermsVersion: CURRENT_REPORT_TERMS.version, claim: { spotType: "ashtray", hostName: "未審査" } } as any,
    { now: RECEIVED, attestationStatus: "verified", submitterHash: "d".repeat(64) });

  const publish = (now: Date) => async (db: SqliteD1) => {
    const out = await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now });
    assert.ok(out.every((o) => o.status !== "refused"), JSON.stringify(out));
    return { added: out.flatMap((o) => (o.status === "applied" && o.spotId ? [o.spotId] : [])), held: [], lifted: [] };
  };

  // ---- 1. canonical apply on the rebuilt database + promotion -----------------------------------------------------
  const p1 = join(dir, "pipeline-1.sqlite"), g1 = join(dir, "green-1.sqlite");
  const r1 = await buildIdPreservingInput(live, p1, [], { now: at("2026-11-12T00:00:00Z"), community: publish(new Date("2026-11-12T00:00:00Z")) });
  assert.equal(r1.community!.added.length, 1);
  const [spotId] = r1.community!.added;
  const bundle1 = await promote(p1, g1);
  const after1 = await entries(g1);
  const listed = JSON.parse(after1.get(spotId)!).spot;
  assert.equal(listed.name, REVIEWED_NAME, "the operator-reviewed name is listed");
  assert.deepEqual([listed.latitude, listed.longitude], [REVIEWED.latitude, REVIEWED.longitude], "the reviewed pin is listed");
  assert.ok(listed.sourceIds.includes(COMMUNITY_SOURCE_ID));
  for (const [id, entry] of official) assert.equal(after1.get(id), entry, `official spot ${id} changed`);
  assert.equal(after1.size, official.size + 1, "only the accepted report is listed");
  for (const needle of PRIVATE) {
    assert.equal(bundle1.includes(needle), false, `the bundle carries ${needle}`);
    assert.equal(JSON.stringify([...after1.values()]).includes(needle), false, `a tile carries ${needle}`);
  }
  assert.equal(bundle1.includes(reportId) && [...after1.values()].some((e) => e.includes(reportId)), false, "the report ID is never in a tile");
  assert.equal(rows(g1, "SELECT count(*) AS n FROM community_publication_archive")[0].n, 1, "the archive row travelled");

  // ---- 2. ordinary source update: a reviewed source is added; publish-accepted runs again and adds nothing -------
  const p2 = join(dir, "pipeline-2.sqlite"), g2 = join(dir, "green-2.sqlite");
  const r2 = await buildIdPreservingInput(g1, p2, ["kassen-nomura-smoking-places"], { now: at("2026-11-13T00:00:00Z"), community: publish(new Date("2026-11-13T00:00:00Z")) });
  assert.deepEqual(r2.community!.added, [], "an archived review is never published twice");
  assert.equal(r2.rebuiltCommunitySpots, 1);
  await promote(p2, g2);
  const after2 = await entries(g2);
  assert.equal(after2.get(spotId), after1.get(spotId), "the community spot keeps its ID and exact entry");
  assert.equal([...after2.values()].filter((e) => e.includes(COMMUNITY_SOURCE_ID)).length, 1, "no duplicate listing");

  // ---- 3. hold -----------------------------------------------------------------------------------------------------
  const holdOp = "hold-0001-sendai";
  const p3 = join(dir, "pipeline-3.sqlite"), g3 = join(dir, "green-3.sqlite");
  await buildIdPreservingInput(g2, p3, [], { now: at("2026-11-14T00:00:00Z"), community: async (db) => {
    const held = await holdCommunitySpot(db, { spotId, reason: "inaccurate", heldBy: "operator", operationId: holdOp, now: new Date("2026-11-14T00:00:00Z") });
    assert.equal(held.status, "held");
    return { added: [], held: [spotId], lifted: [] };
  } });
  await promote(p3, g3);
  assert.equal((await entries(g3)).has(spotId), false, "a held spot is not listed");
  assert.deepEqual(rows(g3, "SELECT spot_id, hold_operation_id FROM community_publication_archive"), [{ spot_id: spotId, hold_operation_id: holdOp }]);

  // ---- 4. rebuild with another source update: the hold is not released ----------------------------------------------
  const p4 = join(dir, "pipeline-4.sqlite"), g4 = join(dir, "green-4.sqlite");
  const r4 = await buildIdPreservingInput(g3, p4, ["kanazawa-artvillage-smoking-places"], { now: at("2026-11-15T00:00:00Z"), community: publish(new Date("2026-11-15T00:00:00Z")) });
  assert.deepEqual(r4.heldCommunitySpots, [spotId]);
  assert.deepEqual(r4.community!.added, [], "a held review is not published again as a new spot");
  await promote(p4, g4);
  assert.equal((await entries(g4)).has(spotId), false, "still held after a rebuild and a promotion");

  // ---- 5. 90-day minimization in REPORTS_DB, then lift: listed again, same ID and entry -------------------------------
  const minimized = new Date("2027-02-15T00:00:00Z");
  await applyReportRetention(reports, { now: minimized });
  const left = reports.raw.prepare("SELECT note, claim_host_name, submitter_hash, redacted_at FROM reports WHERE report_id = ?").get(reportId) as Record<string, unknown>;
  assert.equal(left.note, null); assert.equal(left.claim_host_name, null); assert.equal(left.submitter_hash, null); assert.ok(left.redacted_at);
  const p5 = join(dir, "pipeline-5.sqlite"), g5 = join(dir, "green-5.sqlite");
  await buildIdPreservingInput(g4, p5, [], { now: at("2027-02-16T00:00:00Z"), community: async (db) => {
    const lifted = await liftCommunitySpotHold(db, { spotId, operationId: holdOp, basis: "correctedAndReviewed", liftedBy: "operator", now: new Date("2027-02-16T00:00:00Z") });
    assert.equal(lifted.status, "lifted");
    const again = await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now: new Date("2027-02-16T00:00:00Z") });
    assert.deepEqual(again, [], "a minimized report is never published again");
    return { added: [], held: [], lifted: [spotId] };
  } });
  await promote(p5, g5);
  const after5 = await entries(g5);
  assert.equal(after5.get(spotId), after1.get(spotId), "after minimization and a lift the listing is the reviewed one, under the same ID");
  for (const [id, entry] of official) assert.equal(after5.get(id), entry, `official spot ${id} changed`);
  assert.deepEqual(rows(g5, "SELECT hold_operation_id FROM community_publication_archive"), [{ hold_operation_id: null }]);

  // ---- a retried hold after the lift's rebuild is a replay, not a new hold (ADR-0024 operation IDs stay used) --------
  const p6 = join(dir, "pipeline-6.sqlite");
  await buildIdPreservingInput(g5, p6, [], { now: "2027-02-17T00:00:00Z", community: async (db) => {
    const retried = await holdCommunitySpot(db, { spotId, reason: "inaccurate", heldBy: "operator", operationId: holdOp, now: new Date("2027-02-17T00:00:00Z") });
    assert.equal(retried.status, "alreadyApplied", "the lifted operation is recognised after a rebuild");
    return { added: [], held: [], lifted: [] };
  } });
  assert.equal((await entries(p6)).get(spotId), after1.get(spotId), "and the spot stays listed");
  assert.equal(JSON.parse(String(rows(p6, "SELECT hold_history_json AS h FROM community_publication_archive")[0].h)).length, 1);

  // ---- damage: an altered archive row stops the next rebuild, and no output is left behind ---------------------------
  const damaged = join(dir, "damaged.sqlite");
  { const copy = new DatabaseSync(g5, { readOnly: true }); copy.exec(`VACUUM INTO '${damaged}'`); copy.close(); }
  { const db = new DatabaseSync(damaged);
    // Corruption outside the app's write paths: the trigger is put back so the schema itself still matches.
    const trigger = (db.prepare("SELECT sql FROM sqlite_master WHERE name = 'community_publication_archive_immutable'").get() as { sql: string }).sql;
    db.exec("DROP TRIGGER community_publication_archive_immutable");
    db.exec("UPDATE community_publication_archive SET artifact_json = replace(artifact_json, '仙台', '偽名')");
    db.exec(trigger);
    db.close(); }
  const out = join(dir, "damaged-out.sqlite");
  await assert.rejects(buildIdPreservingInput(damaged, out, [KKR_KANAZAWA_SOURCE_ID], { now: "2027-02-17T00:00:00Z" }), /no longer matches its SHA-256/);
  assert.equal(readdirSync(dir).some((f) => f.startsWith("damaged-out")), false, "no output is left behind");
});

test("a hold placed between the apply and the archive is archived with the spot, so the rebuild keeps it", async () => {
  const reports = reportsD1();
  await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const out = join(dir, "hold-first.sqlite");
  let spotId = "";
  await buildIdPreservingInput(await liveSnapshot(), out, [], { now: "2026-11-12T00:00:00Z", community: async (db) => {
    // A run that stopped after the apply: import and apply by hand, hold, and only then archive.
    const now = new Date("2026-11-12T00:00:00Z");
    const reportId = (reports.raw.prepare("SELECT report_id FROM reports").get() as { report_id: string }).report_id;
    await setReconciliationState(reports, reportId, "queued", now);
    const review = await proposeNewSpotReview(reports, { reportIds: [reportId], locationReportId: reportId, decidedBy: "operator", now, tier: "communityReported" });
    const { artifact } = await exportReview(reports, review, { now });
    assert.equal((await importCommunityArtifact(db, artifact.bytes, { now })).status, "imported");
    const applied = await applyCommunityApplication(db, review, { now });
    assert.equal(applied.status, "applied");
    spotId = (applied as { spotId: string }).spotId;
    assert.equal((await holdCommunitySpot(db, { spotId, reason: "inaccurate", heldBy: "operator", operationId: "hold-before-archive", now })).status, "held");
    assert.equal(await archiveAppliedApplication(db, { applicationId: review, artifactBytes: artifact.bytes }), "archived");
    return { added: [], held: [], lifted: [] };
  } });
  assert.deepEqual(rows(out, "SELECT spot_id, hold_operation_id, hold_reason FROM community_publication_archive"),
    [{ spot_id: spotId, hold_operation_id: "hold-before-archive", hold_reason: "inaccurate" }]);
  assert.equal((await entries(out)).has(spotId), false);
});

test("two accepted reports of one new place in one run are refused as duplicates", async () => {
  const reports = reportsD1();
  await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  await acceptedReport(reports, { latitude: PIN.latitude + 0.00005, longitude: PIN.longitude },
    { latitude: REVIEWED.latitude + 0.00005, longitude: REVIEWED.longitude }, "仙台駅東口 喫煙所");
  const out = join(dir, "duplicate-pair.sqlite");
  const now = new Date("2026-11-12T00:00:00Z");
  await assert.rejects(buildIdPreservingInput(await liveSnapshot(), out, [], { now: "2026-11-12T00:00:00Z", community: async (db) => {
    const done = await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now });
    return { added: done.flatMap((o) => (o.status === "applied" && o.spotId ? [o.spotId] : [])), held: [], lifted: [] };
  } }), /within 25 m/);
  assert.equal(readdirSync(dir).some((f) => f.startsWith("duplicate-pair")), false, "no output is left behind");
});

test("a community release without its archive row is never exported", async () => {
  const reports = reportsD1();
  await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const out = join(dir, "unarchived.sqlite");
  await buildIdPreservingInput(await liveSnapshot(), out, [], { now: "2026-11-12T00:00:00Z", community: async (db) => {
    const done = await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now: new Date("2026-11-12T00:00:00Z") });
    return { added: done.flatMap((o) => (o.status === "applied" && o.spotId ? [o.spotId] : [])), held: [], lifted: [] };
  } });
  const db = new DatabaseSync(out);
  db.exec("DROP TRIGGER community_publication_archive_no_delete; DELETE FROM community_publication_archive;");
  db.close();
  const pipeline = new DatabaseSync(out, { readOnly: true });
  try {
    await assert.rejects(exportPromotionV4(pipeline, join(dir, "unarchived-bundle"), { chunkBytes: 4_000_000 }), /no archive row/);
  } finally { pipeline.close(); }
});

test("a spot held for personal information is scrubbed: no listing content survives the rebuild, the ID and hold stay, no lift", async () => {
  const reports = reportsD1();
  const reportId = await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const now = "2026-11-12T00:00:00Z";
  const p1 = join(dir, "pii-1.sqlite"), g1 = join(dir, "pii-g1.sqlite");
  const r1 = await buildIdPreservingInput(await liveSnapshot(), p1, [], { now, community: async (db) => {
    const out = await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now: new Date(now) });
    return { added: out.flatMap((o) => (o.status === "applied" && o.spotId ? [o.spotId] : [])), held: [], lifted: [] };
  } });
  const [spotId] = r1.community!.added;
  await promote(p1, g1);
  const p2 = join(dir, "pii-2.sqlite"), g2 = join(dir, "pii-g2.sqlite");
  await buildIdPreservingInput(g1, p2, [], { now: "2026-11-13T00:00:00Z", community: async (db) => {
    await holdCommunitySpot(db, { spotId, reason: "personalInformation", heldBy: "operator", operationId: "hold-pii-0001", now: new Date("2026-11-13T00:00:00Z") });
    return { added: [], held: [spotId], lifted: [] };
  } });
  await promote(p2, g2);

  // The scrub refuses a spot not held for personal information.
  await assert.rejects(buildIdPreservingInput(g1, join(dir, "pii-bad.sqlite"), [], { now: "2026-11-14T00:00:00Z", scrub: { spotIds: [spotId], scrubbedBy: "operator" } }),
    /not held for personal information/);

  const p3 = join(dir, "pii-3.sqlite"), g3 = join(dir, "pii-g3.sqlite");
  const r3 = await buildIdPreservingInput(g2, p3, [], { now: "2026-11-14T00:00:00Z", scrub: { spotIds: [spotId], scrubbedBy: "operator" } });
  assert.deepEqual(r3.scrubbedCommunitySpots, [spotId]);
  const bundle3 = await promote(p3, g3);
  for (const [what, text] of [["rebuilt input", readFileSync(p3).toString("latin1") + readFileSync(p3).toString("utf8")],
    ["GREEN", readFileSync(g3).toString("latin1") + readFileSync(g3).toString("utf8")], ["bundle", bundle3]] as const) {
    for (const needle of [REVIEWED_NAME, String(REVIEWED.latitude), reportId]) assert.equal(text.includes(needle), false, `${what} still carries ${needle}`);
  }
  const [row] = rows(g3, "SELECT spot_id, artifact_json, hold_operation_id, hold_reason, scrubbed_by FROM community_publication_archive");
  assert.deepEqual(row, { spot_id: spotId, artifact_json: null, hold_operation_id: "hold-pii-0001", hold_reason: "personalInformation", scrubbed_by: "operator" });

  // Later rebuilds keep the scrubbed row and the reserved ID; a lift is refused; the review is never published again.
  const p4 = join(dir, "pii-4.sqlite");
  await buildIdPreservingInput(g3, p4, [], { now: "2026-11-15T00:00:00Z", community: async (db) => {
    await assert.rejects(liftCommunitySpotHold(db, { spotId, operationId: "hold-pii-0001", basis: "correctedAndReviewed", liftedBy: "operator", now: new Date("2026-11-15T00:00:00Z") }), /scrubbed/);
    assert.equal((await holdCommunitySpot(db, { spotId, reason: "personalInformation", heldBy: "operator", operationId: "hold-pii-0001", now: new Date("2026-11-15T00:00:00Z") })).status, "alreadyApplied");
    assert.deepEqual(await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now: new Date("2026-11-15T00:00:00Z") }), []);
    // The recovery import of the original artifact is refused: scrubbed content never comes back.
    const original = new TextEncoder().encode(String(rows(g2, "SELECT artifact_json AS a FROM community_publication_archive")[0].a));
    const reimport = await importCommunityArtifact(db, original, { now: new Date("2026-11-15T00:00:00Z") });
    assert.equal(reimport.status === "refused" && reimport.reason, "scrubbed");
    // Its operation ID stays used for every other spot.
    const other = (await entries(p3)).keys().next().value!;
    await assert.rejects(holdCommunitySpot(db, { spotId: other, reason: "other", heldBy: "operator", operationId: "hold-pii-0001", now: new Date("2026-11-15T00:00:00Z") }), /was used on/);
    return { added: [], held: [], lifted: [] };
  } });
  assert.equal(rows(p4, "SELECT count(*) AS n FROM community_publication_archive WHERE scrubbed_at IS NOT NULL")[0].n, 1);
  assert.equal((await entries(p4)).has(spotId), false);
  assert.throws(() => { const db = new DatabaseSync(p4); try { db.exec("UPDATE community_publication_archive SET hold_operation_id = NULL, hold_reason = NULL, held_by = NULL, held_at = NULL"); } finally { db.close(); } });
});

test("reports:publish: dry run, then apply with the dry-run count, resume after a stop, and refusals that write nothing", async () => {
  const { runReportsPublish } = await import("../scripts/reports-publish.ts");
  const reports = reportsD1();
  await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const snapshot = await liveSnapshot();
  const now = new Date("2026-11-12T00:00:00Z");
  const quiet = () => {};
  const reviewsBefore = () => (reports.raw.prepare("SELECT count(*) AS n FROM report_reviews").get() as { n: number }).n;

  const lines: string[] = [];
  const dry = await runReportsPublish({ reports, snapshot, work: join(dir, "pub-dry"), decidedBy: "operator", store: "local", mode: "dry-run", now, log: (l) => lines.push(l) });
  assert.ok(lines.some((l) => l.includes("  publish    ") && l.includes(REVIEWED_NAME)), "the dry run lists what it would publish");
  assert.equal(dry.pending, 1);
  assert.deepEqual(Object.keys(dry.steps), ["preflight", "pending", "rebuild", "bundle", "check", "plan"]);
  assert.equal(reviewsBefore(), 0, "a dry run writes nothing to REPORTS_DB");

  await assert.rejects(runReportsPublish({ reports, snapshot, work: join(dir, "pub-wrong"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 2, now, log: quiet }),
    /1 accepted place\(s\) are pending now, but --expect-added is 2/);
  assert.equal(reviewsBefore(), 0);
  await assert.rejects(runReportsPublish({ reports, snapshot, work: join(dir, "pub-no"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet,
    confirm: async () => false }), /not confirmed/);
  assert.equal(reviewsBefore(), 0, "an unconfirmed run writes nothing");
  await assert.rejects(runReportsPublish({ reports, snapshot, work: new URL("../tmp-publish", import.meta.url).pathname, decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet }),
    /outside the repository/);

  // A run that stops after the rebuild (here: the bundle step fails on a missing directory) resumes and finishes.
  const work = join(dir, "pub-apply");
  const audit = await runReportsPublish({ reports, snapshot, work, decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet });
  const [spotId] = audit.steps.rebuild!.addedSpotIds as string[];
  assert.equal(audit.steps.check!.newPlaces, 1);
  assert.equal(JSON.parse((await entries(join(work, "green-rehearsal.sqlite"))).get(spotId)!).spot.name, REVIEWED_NAME);
  const text = readFileSync(join(work, "audit.json"), "utf8");
  for (const needle of [...PRIVATE, ...(reports.raw.prepare("SELECT report_id FROM reports").all() as { report_id: string }[]).map((r) => r.report_id)]) {
    assert.equal(text.includes(needle), false, `the audit carries ${needle}`);
  }

  const saved = JSON.parse(text);
  delete saved.steps.plan; delete saved.steps.check;
  writeFileSync(join(work, "audit.json"), JSON.stringify(saved));
  const resumed = await runReportsPublish({ reports, snapshot, work, decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet });
  assert.deepEqual(resumed.steps.rebuild!.addedSpotIds, [spotId], "the rebuild is never repeated: the same new ID");
  assert.equal(resumed.steps.bundle!.wholeBundleSha256, audit.steps.bundle!.wholeBundleSha256);
  assert.ok(resumed.steps.plan);

  // A hold through the command, on a snapshot that lists the new place: gone from the rehearsal, others unchanged.
  const listedGreen = join(dir, "pub-green-listed.sqlite");
  { const g = new DatabaseSync(join(work, "green-rehearsal.sqlite"), { readOnly: true }); g.exec(`VACUUM INTO '${listedGreen}'`); g.close(); }
  // An unrelated accepted report waits in the queue; --holds-only removes the listing without publishing it.
  await acceptedReport(reports, { latitude: 38.27, longitude: 140.9 }, { latitude: 38.27001, longitude: 140.90001 }, "仙台 別の喫煙所");
  const reviewsBeforeHold = reviewsBefore();
  const held = await runReportsPublish({ reports, snapshot: listedGreen, work: join(dir, "pub-hold"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 0, now,
    log: quiet, holdsOnly: true, holds: [{ spotId, reason: "personalInformation", operationId: "hold-pub-0001" }] });
  assert.equal(held.steps.check!.newlyHeld, 1);
  assert.equal(held.steps.check!.newPlaces, 0);
  assert.equal(reviewsBefore(), reviewsBeforeHold, "a holds-only run writes no review");

  // The next run scrubs it: the rehearsal GREEN keeps the row, not the content.
  const heldGreen = join(dir, "pub-green-held.sqlite");
  { const g = new DatabaseSync(join(dir, "pub-hold", "green-rehearsal.sqlite"), { readOnly: true }); g.exec(`VACUUM INTO '${heldGreen}'`); g.close(); }
  await assert.rejects(runReportsPublish({ reports, snapshot: heldGreen, work: join(dir, "pub-scrub-bad"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 0, now,
    log: quiet, scrub: [spotId] }), /only with --holds-only/);
  const scrubbed = await runReportsPublish({ reports, snapshot: heldGreen, work: join(dir, "pub-scrub"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 0, now,
    log: quiet, holdsOnly: true, scrub: [spotId] });
  assert.deepEqual(scrubbed.steps.rebuild!.scrubbedSpotIds, [spotId]);
  assert.deepEqual(rows(join(dir, "pub-scrub", "green-rehearsal.sqlite"), "SELECT artifact_json FROM community_publication_archive WHERE spot_id = '" + spotId + "'"), [{ artifact_json: null }]);
  assert.equal((await entries(join(dir, "pub-hold", "green-rehearsal.sqlite"))).has(spotId), false);

  // The same work directory against another report store is refused.
  await assert.rejects(runReportsPublish({ reports, snapshot, work, decidedBy: "operator", store: "production:x", mode: "apply", expectAdded: 1, now, log: quiet }), /other options/);
  // A resumed run asking for something else (here a hold) is refused rather than skipping the request.
  await assert.rejects(runReportsPublish({ reports, snapshot, work, decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet,
    holds: [{ spotId, reason: "other", operationId: "hold-pub-late" }] }), /other options/);
  // A plan altered after it was recorded is refused, not reported ready.
  const planFile = readdirSync(join(work, "plan")).find((f) => f.endsWith(".json"))!;
  const original = readFileSync(join(work, "plan", planFile));
  writeFileSync(join(work, "plan", planFile), original.toString().replace(/"/, '"x'));
  await assert.rejects(runReportsPublish({ reports, snapshot, work, decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet }));
  writeFileSync(join(work, "plan", planFile), original);
  // A directory the command did not create is never used (nothing in it is deleted).
  const foreign = join(dir, "pub-foreign");
  mkdirSync(join(foreign, "bundle"), { recursive: true });
  writeFileSync(join(foreign, "bundle", "keep.txt"), "mine");
  await assert.rejects(runReportsPublish({ reports, snapshot, work: foreign, decidedBy: "operator", store: "local", mode: "dry-run", now, log: quiet }), /new or empty/);
  assert.equal(readFileSync(join(foreign, "bundle", "keep.txt"), "utf8"), "mine");

  // A rebuilt input that changed after it was recorded is refused before use.
  const input = new DatabaseSync(join(work, "input.sqlite"));
  input.exec("CREATE TABLE tamper (x)");
  input.close();
  await assert.rejects(runReportsPublish({ reports, snapshot, work, decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: quiet }), /changed or disappeared/);
});

test("reports:publish leaves a duplicate place out before writing anything, and publishes the rest", async () => {
  const { runReportsPublish } = await import("../scripts/reports-publish.ts");
  const reports = reportsD1();
  await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  await acceptedReport(reports, PIN, { latitude: REVIEWED.latitude + 0.00005, longitude: REVIEWED.longitude }, "仙台駅東口 喫煙所");
  const snapshot = await liveSnapshot();
  const now = new Date("2026-11-12T00:00:00Z");
  const dry = await runReportsPublish({ reports, snapshot, work: join(dir, "dup-dry"), decidedBy: "operator", store: "local", mode: "dry-run", now, log: () => {} });
  assert.deepEqual([dry.pending, dry.skippedDuplicates], [1, 1]);
  const applied = await runReportsPublish({ reports, snapshot, work: join(dir, "dup-apply"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: () => {} });
  assert.equal(applied.steps.check!.newPlaces, 1);
  assert.equal((reports.raw.prepare("SELECT count(*) AS n FROM report_reviews").get() as { n: number }).n, 1, "the left-out place was not exported");
});

test("reports:publish dry run names a place the proposal would refuse, and apply leaves it out with nothing written", async () => {
  const { runReportsPublish } = await import("../scripts/reports-publish.ts");
  const reports = reportsD1();
  await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const odd = await acceptedReport(reports, { latitude: 38.3, longitude: 140.95 }, { latitude: 38.30001, longitude: 140.95001 }, "仙台 種類不明");
  // What an unknown spot type looks like after acceptance: the reviewed classification left unknown.
  for (const { name } of reports.raw.prepare("SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'report_corrections'").all() as { name: string }[]) {
    reports.raw.exec(`DROP TRIGGER ${name}`);
  }
  reports.raw.prepare("UPDATE report_corrections SET claim_spot_type = 'unknown' WHERE report_id = ?").run(odd);
  const snapshot = await liveSnapshot();
  const now = new Date("2026-11-12T00:00:00Z");
  const lines: string[] = [];
  const dry = await runReportsPublish({ reports, snapshot, work: join(dir, "odd-dry"), decidedBy: "operator", store: "local", mode: "dry-run", now, log: (l) => lines.push(l) });
  assert.deepEqual([dry.pending, dry.refusedByProposal], [1, 1]);
  assert.ok(lines.some((l) => l.includes("left out") && l.includes(odd)), lines.join("\n"));
  const applied = await runReportsPublish({ reports, snapshot, work: join(dir, "odd-apply"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now, log: () => {} });
  assert.equal(applied.steps.check!.newPlaces, 1);
  assert.equal((reports.raw.prepare("SELECT reconciliation_state AS s FROM report_moderation WHERE report_id = ?").get(odd) as { s: string }).s, "notQueued", "the refused place was not touched");
});

test("reports:publish previews a multi-report review at its adopted report, and never lifts alongside new places", async () => {
  const { runReportsPublish } = await import("../scripts/reports-publish.ts");
  const reports = reportsD1();
  const first = await acceptedReport(reports, PIN, REVIEWED, "先に届いた方の名称");
  const second = await acceptedReport(reports, { latitude: PIN.latitude + 0.0001, longitude: PIN.longitude }, { latitude: REVIEWED.latitude + 0.0001, longitude: REVIEWED.longitude }, REVIEWED_NAME, "e".repeat(64));
  const now = new Date("2026-11-12T00:00:00Z");
  for (const id of [first, second]) await setReconciliationState(reports, id, "queued", now);
  // Two reporters, one place: the operator adopts the later report's pin and name.
  await proposeNewSpotReview(reports, { reportIds: [first, second], locationReportId: second, decidedBy: "operator", now, tier: "communityVerified" });
  const lines: string[] = [];
  const dry = await runReportsPublish({ reports, snapshot: await liveSnapshot(), work: join(dir, "adopted-dry"), decidedBy: "operator", store: "local", mode: "dry-run", now, log: (l) => lines.push(l) });
  assert.equal(dry.pending, 1);
  const listed = lines.join("\n");
  assert.ok(listed.includes(REVIEWED_NAME) && !listed.includes("先に届いた方の名称"), listed);
  await assert.rejects(runReportsPublish({ reports, snapshot: await liveSnapshot(), work: join(dir, "lift-mixed"), decidedBy: "operator", store: "local", mode: "apply", expectAdded: 1, now,
    log: () => {}, lifts: [{ spotId: "sp_x", operationId: "hold-xxxx", basis: "heldInError" }] }), /--lift runs only with --holds-only/);
});

test("a report on its minimization deadline day is refused before export, as the canonical apply would refuse it", async () => {
  const reports = reportsD1();
  const reportId = await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const { minimize_after } = reports.raw.prepare("SELECT minimize_after FROM reports WHERE report_id = ?").get(reportId) as { minimize_after: string };
  // Earlier the same UTC day than the deadline instant: the timestamp check alone would accept it.
  const sameDay = new Date(`${minimize_after.slice(0, 10)}T00:00:01Z`);
  assert.ok(sameDay.toISOString() < minimize_after);
  const input = { reportIds: [reportId], locationReportId: reportId, tier: "communityReported" as const };
  assert.match(String(await checkNewSpotProposal(reports, { ...input, now: sameDay })), /minimization deadline today/);
  assert.equal(await checkNewSpotProposal(reports, { ...input, now: new Date("2026-11-12T00:00:00Z") }), null);
});

test("publish-accepted refuses a confirmed report whose review changed after the preview", async () => {
  const reports = reportsD1();
  const reportId = await acceptedReport(reports, PIN, REVIEWED, REVIEWED_NAME);
  const now = new Date("2026-11-12T00:00:00Z");
  await setReconciliationState(reports, reportId, "queued", now);
  // The preview saw no review; another operator proposes one before the write.
  await proposeNewSpotReview(reports, { reportIds: [reportId], locationReportId: reportId, decidedBy: "operator", now, tier: "communityReported" });
  const db = new SqliteD1(migratedSqlite());
  const out = await publishAcceptedNewSpots(reports, db, { decidedBy: "operator", now, onlyReportIds: new Map([[reportId, null]]) });
  assert.deepEqual(out.map((o) => [o.status, o.status === "refused" && o.step]), [["refused", "confirm"]]);
  assert.equal((reports.raw.prepare("SELECT state FROM report_reviews").get() as { state: string }).state, "proposed", "nothing was exported");
});
