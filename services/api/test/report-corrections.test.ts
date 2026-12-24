// ADR-0023: operator corrections (REPORTS_DB 0012) and the reviewed name of a new spot (DATA_DB 0034, community v4).
// The reporter's original is never changed; a correction is an append-only snapshot; the newest one is what the review
// adopts; the reviewed name is the only text that reaches the canonical spot, and minimization clears corrections.
import { test } from "node:test";
import assert from "node:assert/strict";
import { isoSeconds } from "../src/db.ts";
import { COMMUNITY_HEADER_V4 } from "../src/pipeline/community-adapter.ts";
import { applyCommunityApplication } from "../src/pipeline/community-reconciliation.ts";
import { AdminReviewError, applyAdminCorrection, applyAdminDecision, getAdminReport, type AdminCorrection } from "../src/reports/admin-review.ts";
import { validDisplayName } from "../src/reports/corrections.ts";
import { createReport } from "../src/reports/create.ts";
import { openArtifact } from "../src/reports/evidence-artifact.ts";
import { recordModerationDecision, setReconciliationState } from "../src/reports/moderation.ts";
import { applyReportRetention } from "../src/reports/retention.ts";
import { exportReview, proposeNewSpotReview } from "../src/reports/review.ts";
import { CURRENT_REPORT_TERMS } from "../src/reports/terms.ts";
import { importCommunityArtifact } from "../src/pipeline/community-artifact.ts";
import { approveEvidencePhoto } from "./support/evidence-photo.ts";
import { sequentialSpotIds } from "./support/fixture.ts";
import { importAllReviewedSources } from "./support/reviewed-fixtures.ts";
import { stores } from "./support/community.ts";
import type { SqliteD1 } from "./support/sqlite-d1.ts";

type Row = Record<string, any>;
const RECEIVED = new Date("2026-09-21T03:00:00Z");
const LATER = new Date("2026-09-22T03:00:00Z");
const PIN = { latitude: 35.71201, longitude: 139.77701 };
const FIXED = { latitude: 35.71231, longitude: 139.77744 };
const CLAIMS = { spotType: "designatedOutdoorArea", spotSubtype: null, accessType: "public", accessDetail: null, hostType: "station",
  environment: "outdoor", supportsPaper: "yes", supportsHeated: "unknown" } as const;
const one = (db: SqliteD1, sql: string, ...p: any[]) => ({ ...(db.raw.prepare(sql).get(...p) as Row) });
const code = (c: string) => (e: unknown) => e instanceof AdminReviewError && e.code === c;

async function pending(db: SqliteD1): Promise<string> {
  const { reportId } = await createReport(db, {
    schemaVersion: 1, type: "missing", installId: "8f1c4d2e-0a3b-4c5d-8e9f-0a1b2c3d4e5f", proposedLocation: PIN, note: "private note",
    acceptedTermsVersion: CURRENT_REPORT_TERMS.version, claim: { spotType: "ashtray", accessType: "unknown", hostName: "駅の東口 灰皿" },
  } as any, { now: RECEIVED, attestationStatus: "verified", submitterHash: "a".repeat(64) });
  return reportId;
}

async function correction(db: SqliteD1, reportId: string, over: Partial<AdminCorrection> = {}, at = RECEIVED): Promise<AdminCorrection> {
  return { reportId, expectedVersion: (await getAdminReport(db, reportId, at)).version, operationId: crypto.randomUUID(), decidedBy: "operator",
    displayName: "上野駅東口 指定喫煙所", latitude: FIXED.latitude, longitude: FIXED.longitude, claims: { ...CLAIMS }, ...over };
}

test("a correction is an append-only snapshot beside the untouched original, with history and idempotent replay", async () => {
  const { reports: db } = stores();
  const id = await pending(db);
  const original = one(db, "SELECT proposed_latitude, claim_spot_type, claim_host_name FROM reports WHERE report_id = ?", id);

  const first = await correction(db, id, { displayName: "上野駅東口" });
  const r1 = await applyAdminCorrection(db, first, RECEIVED);
  assert.equal(r1.replayed, false);
  assert.equal((await applyAdminCorrection(db, first, RECEIVED)).replayed, true, "the same confirmation is a replay");
  await assert.rejects(applyAdminCorrection(db, { ...first, displayName: "別名" }, RECEIVED), code("operationConflict"));
  await assert.rejects(applyAdminCorrection(db, { ...(await correction(db, id)), expectedVersion: first.expectedVersion }, RECEIVED), code("staleDecision"));

  await applyAdminCorrection(db, await correction(db, id), new Date(RECEIVED.getTime() + 1000));
  const detail = await getAdminReport(db, id, LATER);
  assert.deepEqual(detail.corrections.map((c) => c.displayName), ["上野駅東口", "上野駅東口 指定喫煙所"], "history, oldest first");
  assert.equal(detail.effectiveCorrection?.displayName, "上野駅東口 指定喫煙所");
  assert.deepEqual([detail.report.proposed_latitude, detail.report.claim_spot_type, detail.report.claim_host_name],
    [original.proposed_latitude, original.claim_spot_type, original.claim_host_name], "the reporter's original is shown unchanged");
  assert.deepEqual(one(db, "SELECT proposed_latitude, claim_spot_type, claim_host_name FROM reports WHERE report_id = ?", id), original);
  assert.throws(() => db.raw.exec("UPDATE report_corrections SET display_name = 'x'"), /only minimization/);
});

test("corrections are validated and refused once a report is no longer open for review", async () => {
  const { reports: db } = stores();
  const id = await pending(db);
  for (const bad of [{ displayName: "a,b" }, { displayName: " 前後空白" }, { displayName: "x".repeat(61) }, { displayName: "改行\nあり" },
    { latitude: 51.5, longitude: -0.12 }, { latitude: 35.7, longitude: null as any },
    { claims: { ...CLAIMS, spotType: "bar" } as any }, { claims: { ...CLAIMS, accessDetail: "ticketedUsersOnly" } as any }]) {
    await assert.rejects(applyAdminCorrection(db, await correction(db, id, bad), RECEIVED), code("invalidCorrection"), JSON.stringify(bad));
  }
  assert.equal(validDisplayName("喫煙所（屋外）"), true);
  await approveEvidencePhoto(db, id, RECEIVED);
  await applyAdminDecision(db, { reportId: id, state: "accepted", reason: "confirmed", expectedVersion: (await getAdminReport(db, id, RECEIVED)).version,
    operationId: crypto.randomUUID(), privacyChecked: true, decidedBy: "operator" }, RECEIVED);
  await assert.rejects(applyAdminCorrection(db, await correction(db, id), RECEIVED), code("correctionNotApplicable"));
  assert.throws(() => db.raw.prepare(`INSERT INTO report_corrections (operation_id, report_id, corrected_by, corrected_at, request_hash)
    VALUES ('op', ?, 'operator', ?, ?)`).run(id, isoSeconds(RECEIVED), "0".repeat(64)), /not open for review/, "0012 enforces the same premise");
});

test("the review adopts the corrected pin, classification and name; the canonical spot carries the reviewed name", async () => {
  const s = stores();
  await importAllReviewedSources(s.data, isoSeconds(RECEIVED));
  const id = await pending(s.reports);
  await applyAdminCorrection(s.reports, await correction(s.reports, id), RECEIVED);
  await approveEvidencePhoto(s.reports, id, RECEIVED);
  await applyAdminDecision(s.reports, { reportId: id, state: "accepted", reason: "confirmed", expectedVersion: (await getAdminReport(s.reports, id, RECEIVED)).version,
    operationId: crypto.randomUUID(), privacyChecked: true, decidedBy: "operator" }, RECEIVED);
  await setReconciliationState(s.reports, id, "queued", RECEIVED);

  const reviewId = await proposeNewSpotReview(s.reports, { reportIds: [id], tier: "communityReported", locationReportId: id, decidedBy: "operator", now: LATER });
  const { artifact } = await exportReview(s.reports, reviewId, { now: LATER });
  const opened = await openArtifact(artifact.bytes);
  assert.ok(opened.ok);
  const content = opened.artifact.content;
  assert.equal(content.review.displayName, "上野駅東口 指定喫煙所");
  assert.deepEqual([content.evidence[0].latitude, content.evidence[0].longitude], [FIXED.latitude, FIXED.longitude]);
  assert.deepEqual(content.evidence[0].claims, CLAIMS);
  assert.doesNotMatch(new TextDecoder().decode(artifact.bytes), /private note|駅の東口 灰皿/, "reporter free text never crosses");
  assert.equal((await exportReview(s.reports, reviewId, { now: LATER })).status, "reExported", "the frozen correction reproduces the artifact");

  assert.equal((await importCommunityArtifact(s.data, artifact.bytes, { now: LATER })).status, "imported");
  assert.equal((await importCommunityArtifact(s.data, artifact.bytes, { now: LATER })).status, "alreadyImported", "re-running the import never duplicates");
  const applied = await applyCommunityApplication(s.data, reviewId, { now: LATER, newSpotId: sequentialSpotIds("N") });
  assert.equal(applied.status, "applied");
  assert.deepEqual(await applyCommunityApplication(s.data, reviewId, { now: LATER }), { status: "alreadyApplied", releaseId: (applied as any).releaseId });
  const spot = one(s.data, "SELECT name, latitude, longitude, spot_type, access_type FROM spots WHERE spot_id = ?", (applied as any).spotId);
  assert.deepEqual(spot, { name: "上野駅東口 指定喫煙所", latitude: FIXED.latitude, longitude: FIXED.longitude, spot_type: "designatedOutdoorArea", access_type: "public" });
  const record = one(s.data, "SELECT raw_values_json FROM source_records WHERE release_id = ?", (applied as any).releaseId);
  assert.equal(JSON.parse(record.raw_values_json).length, COMMUNITY_HEADER_V4.length);
  assert.throws(() => s.data.raw.exec("UPDATE community_reconciliation_applications SET display_name = 'x'"), /reviewed name/);
});

test("minimization clears correction values and keeps only who corrected when", async () => {
  const { reports: db } = stores();
  const id = await pending(db);
  await applyAdminCorrection(db, await correction(db, id), RECEIVED);
  const late = new Date(Date.parse(one(db, "SELECT minimize_after FROM reports WHERE report_id = ?", id).minimize_after) + 60_000);
  assert.equal((await getAdminReport(db, id, late)).corrections[0].displayName, null, "hidden past the deadline before the pass runs");
  await applyReportRetention(db, { now: late });
  const row = one(db, "SELECT display_name, latitude, claim_spot_type, corrected_by, cleared_at FROM report_corrections WHERE report_id = ?", id);
  assert.deepEqual([row.display_name, row.latitude, row.claim_spot_type, row.corrected_by, typeof row.cleared_at], [null, null, null, "operator", "string"]);
});

test("publish-accepted: one command from acceptance to a named canonical spot; re-running never duplicates", async () => {
  const { publishAcceptedNewSpots } = await import("../src/pipeline/publish-accepted.ts");
  const s = stores();
  await importAllReviewedSources(s.data, isoSeconds(RECEIVED));
  const named = await pending(s.reports);
  await applyAdminCorrection(s.reports, await correction(s.reports, named), RECEIVED);
  const unchecked = await pending(s.reports);
  await approveEvidencePhoto(s.reports, named, RECEIVED);
  await applyAdminDecision(s.reports, { reportId: named, state: "accepted", reason: "confirmed", expectedVersion: (await getAdminReport(s.reports, named, RECEIVED)).version,
    operationId: crypto.randomUUID(), privacyChecked: true, decidedBy: "operator" }, RECEIVED);
  // A step that refuses one report leaves it as it is and the others continue: accepted through the legacy CLI path
  // with neither a photo nor an independent check, it is refused at review.
  await recordModerationDecision(s.reports, unchecked, { state: "accepted", decidedBy: "operator", reason: "confirmed", now: RECEIVED });
  const kept: string[] = [];
  const first = await publishAcceptedNewSpots(s.reports, s.data, { decidedBy: "operator", now: LATER, keepArtifact: (sha) => kept.push(sha), newSpotId: sequentialSpotIds("P") });
  const byId = Object.fromEntries(first.map((r) => [r.reportId, r]));
  assert.equal(byId[named].status, "applied");
  assert.deepEqual([byId[unchecked].status, (byId[unchecked] as any).step], ["refused", "propose"]);
  assert.equal(one(s.data, "SELECT name FROM spots WHERE spot_id = ?", (byId[named] as any).spotId).name, "上野駅東口 指定喫煙所");
  const second = await publishAcceptedNewSpots(s.reports, s.data, { decidedBy: "operator", now: LATER });
  assert.equal(second.some((r) => r.reportId === named), false, "a published report is finished and skipped, so it never crowds out new ones");
  assert.equal(one(s.data, "SELECT count(*) AS n FROM spots WHERE name = '上野駅東口 指定喫煙所'").n, 1, "no double listing");
  assert.equal(kept.length, 1);
});

test("duplicate candidates follow the corrected pin, so an existing place there is not missed", async () => {
  const { duplicateCandidates } = await import("../src/pipeline/community-evidence.ts");
  const s = stores();
  const now = isoSeconds(RECEIVED);
  const moved = { latitude: 35.7150, longitude: 139.7800 }; // ~300 m from the reporter's pin
  s.data.raw.prepare(`INSERT INTO spots(spot_id,name,latitude,longitude,tile_z,tile_x,tile_y,tile_id,spot_type,lifecycle,evidence_quality,evidence_quality_version,resolver_version,created_at,updated_at)
    VALUES('sp_existing_at_fix','既存',?,?,14,14553,6449,'14/14553/6449','designatedOutdoorArea','active','unknown','t','t',?,?)`).run(moved.latitude, moved.longitude, now, now);
  const id = await pending(s.reports);
  const near = async () => (await duplicateCandidates(s.reports, s.data, { reportIds: [id], now: RECEIVED }))[0]?.nearbySpots.map((n) => n.spotId) ?? [];
  assert.deepEqual(await near(), [], "nothing near the reporter's pin");
  await applyAdminCorrection(s.reports, await correction(s.reports, id, { latitude: moved.latitude, longitude: moved.longitude }), RECEIVED);
  assert.deepEqual(await near(), ["sp_existing_at_fix"], "the existing place at the corrected pin is a duplicate candidate");
});

test("a correction without a name never publishes the reporter's facility name", async () => {
  const s = stores();
  await importAllReviewedSources(s.data, isoSeconds(RECEIVED));
  const id = await pending(s.reports); // the reporter typed hostName "駅の東口 灰皿"
  await applyAdminCorrection(s.reports, await correction(s.reports, id, { displayName: null }), RECEIVED);
  await approveEvidencePhoto(s.reports, id, RECEIVED);
  await applyAdminDecision(s.reports, { reportId: id, state: "accepted", reason: "confirmed", expectedVersion: (await getAdminReport(s.reports, id, RECEIVED)).version,
    operationId: crypto.randomUUID(), privacyChecked: true, decidedBy: "operator" }, RECEIVED);
  const { publishAcceptedNewSpots } = await import("../src/pipeline/publish-accepted.ts");
  const [result] = await publishAcceptedNewSpots(s.reports, s.data, { decidedBy: "operator", now: LATER, newSpotId: sequentialSpotIds("Q") });
  assert.equal(result.status, "applied");
  assert.equal(one(s.data, "SELECT name FROM spots WHERE spot_id = ?", (result as any).spotId).name, null);
  assert.equal(one(s.data, "SELECT count(*) AS n FROM source_records WHERE raw_values_json LIKE '%駅の東口%'").n, 0);
});

test("a deletion request before the 90-day schedule: the same minimization, now, for one report only", async () => {
  const { redactReportNow } = await import("../src/reports/retention.ts");
  const { reports: db } = stores();
  const id = await pending(db);
  const untouched = await pending(db);
  await applyAdminCorrection(db, await correction(db, id), RECEIVED);
  assert.deepEqual(await redactReportNow(db, id, { now: RECEIVED }), { status: "redacted" });
  const r = one(db, "SELECT note, proposed_latitude, claim_host_name, submitter_hash, redacted_at FROM reports WHERE report_id = ?", id);
  assert.deepEqual([r.note, r.proposed_latitude, r.claim_host_name, r.submitter_hash, r.redacted_at], [null, null, null, null, isoSeconds(RECEIVED)]);
  const c = one(db, "SELECT display_name, latitude, corrected_by, cleared_at FROM report_corrections WHERE report_id = ?", id);
  assert.deepEqual([c.display_name, c.latitude, c.corrected_by, c.cleared_at], [null, null, "operator", isoSeconds(RECEIVED)], "corrections are minimized too");
  assert.equal(one(db, "SELECT redacted_at FROM reports WHERE report_id = ?", untouched).redacted_at, null, "other reports are untouched");
  assert.deepEqual(await redactReportNow(db, id, { now: RECEIVED }), { status: "alreadyRedacted" });
  await assert.rejects(redactReportNow(db, "rp_00000000000000000000000000", { now: RECEIVED }), /no report/);
});
