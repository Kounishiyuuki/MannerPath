// One step from "accepted in the admin tool" to "applied in the local canonical DATA_DB" for new places (ADR-0023 §3).
// It only composes the existing guarded steps, in order, for every accepted new-spot report:
//
//   REPORTS_DB  queue -> proposeNewSpotReview (communityReported, one report) -> exportReview (sealed artifact)
//   DATA_DB     importCommunityArtifact -> applyCommunityApplication
//
// Every step is already idempotent, so a run that stopped half-way is simply run again: an existing review is reused
// (re-export returns the same bytes), an imported artifact answers alreadyImported, an applied application answers
// alreadyApplied. No report reaches canonical data twice (the ledger refuses reused evidence). A report that a step
// refuses is reported with the step and reason and left as it is; the others continue. Publication to staging or
// production stays the separate reviewed promotion (docs/OPERATIONS.md): this never touches a remote canonical DB.
import { type Db } from "../db.ts";
import { setReconciliationState } from "../reports/moderation.ts";
import { ReviewError, exportReview, proposeNewSpotReview } from "../reports/review.ts";
import { archiveAppliedApplication } from "./community-archive.ts";
import { importCommunityArtifact } from "./community-artifact.ts";
import { CommunityReconciliationError, applyCommunityApplication } from "./community-reconciliation.ts";

export type PublishOutcome =
  | { reportId: string; status: "applied" | "alreadyApplied"; reviewId: string; artifactSha256: string; spotId?: string }
  | { reportId: string; status: "refused"; step: "confirm" | "queue" | "propose" | "export" | "import" | "apply" | "archive"; reason: string };

export interface PublishOptions {
  decidedBy: string;
  now: Date;
  /** Receives each sealed artifact so the operator keeps the exact bytes that crossed (as `export` does). */
  keepArtifact?: (sha256: string, bytes: Uint8Array) => void;
  limit?: number;
  /** Only these reports, when given: the batch an operator confirmed; anything accepted later waits for the next run. */
  /** The confirmed batch: report → the review it had at the preview (null: none yet). A report whose review changed since is refused. */
  onlyReportIds?: ReadonlyMap<string, string | null>;
  newSpotId?: () => string;
}

/**
 * Accepted new-spot reports still to finish, oldest first, with the open review that already covers each, if any.
 * A report is finished once its application is applied in this canonical DB; those are skipped before the limit, so
 * published reports never crowd out new ones. An `applied` report store row whose canonical step did not complete
 * (a run stopped after export) is still listed and resumes.
 */
export async function acceptedNewSpots(reports: Db, data: Db, limit: number) {
  const { results } = await reports.prepare(
    `SELECT r.report_id, m.reconciliation_state,
            (SELECT v.review_id FROM report_review_evidence e JOIN report_reviews v ON v.review_id = e.review_id
             WHERE e.report_id = r.report_id AND v.state <> 'withdrawn' ORDER BY v.decided_at DESC LIMIT 1) AS review_id
     FROM reports r JOIN report_moderation m ON m.report_id = r.report_id
     WHERE r.report_type = 'missing' AND m.state = 'accepted' AND m.reconciliation_state IN ('notQueued', 'queued', 'applied')
       AND r.redacted_at IS NULL
     ORDER BY r.received_at, r.report_id`,
  ).all<{ report_id: string; reconciliation_state: string; review_id: string | null }>();
  const open = [];
  for (const row of results) {
    if (open.length >= limit) break;
    if (row.review_id !== null) {
      // Finished means archived (ADR-0025): the archive travels with every promotion, so an archived review is never
      // published twice, and one applied but not yet archived (a run that stopped) resumes and is archived.
      const done = await data.prepare("SELECT 1 AS n FROM community_publication_archive WHERE application_id = ?")
        .bind(row.review_id).first();
      if (done) continue;
    }
    open.push(row);
  }
  return open;
}

const reason = (e: unknown) => e instanceof ReviewError || e instanceof CommunityReconciliationError ? e.message : "unexpected error";

export async function publishAcceptedNewSpots(reports: Db, data: Db, opts: PublishOptions): Promise<PublishOutcome[]> {
  if (!/^[a-zA-Z0-9._-]{1,64}$/.test(opts.decidedBy)) throw new Error("publish: decidedBy must be an operator name");
  const out: PublishOutcome[] = [];
  for (const row of await acceptedNewSpots(reports, data, Math.min(Math.max(opts.limit ?? 50, 1), 200))) {
    const reportId = row.report_id;
    if (opts.onlyReportIds && !opts.onlyReportIds.has(reportId)) continue;
    if (opts.onlyReportIds && opts.onlyReportIds.get(reportId) !== row.review_id) {
      out.push({ reportId, status: "refused", step: "confirm", reason: "its review changed after the preview; run the command again to see the current place" });
      continue;
    }
    if (row.reconciliation_state === "notQueued") {
      try { await setReconciliationState(reports, reportId, "queued", opts.now); }
      catch (e) { out.push({ reportId, status: "refused", step: "queue", reason: reason(e) }); continue; }
    }
    let reviewId = row.review_id;
    if (reviewId === null) {
      try {
        reviewId = await proposeNewSpotReview(reports, { reportIds: [reportId], tier: "communityReported", locationReportId: reportId, decidedBy: opts.decidedBy, now: opts.now });
      } catch (e) { out.push({ reportId, status: "refused", step: "propose", reason: reason(e) }); continue; }
    }
    let artifact;
    try { artifact = (await exportReview(reports, reviewId, { now: opts.now })).artifact; }
    catch (e) { out.push({ reportId, status: "refused", step: "export", reason: reason(e) }); continue; }
    opts.keepArtifact?.(artifact.sha256, artifact.bytes);
    const imported = await importCommunityArtifact(data, artifact.bytes, { now: opts.now });
    if (imported.status !== "imported" && imported.status !== "alreadyImported") {
      out.push({ reportId, status: "refused", step: "import", reason: imported.status === "refused" ? `${imported.reason}: ${imported.detail}` : imported.status });
      continue;
    }
    try {
      const applied = await applyCommunityApplication(data, reviewId, { now: opts.now, newSpotId: opts.newSpotId });
      try { await archiveAppliedApplication(data, { applicationId: reviewId, artifactBytes: artifact.bytes }); }
      catch (e) { out.push({ reportId, status: "refused", step: "archive", reason: (e as Error).message }); continue; }
      out.push(applied.status === "applied"
        ? { reportId, status: "applied", reviewId, artifactSha256: artifact.sha256, spotId: applied.spotId }
        : { reportId, status: "alreadyApplied", reviewId, artifactSha256: artifact.sha256 });
    } catch (e) { out.push({ reportId, status: "refused", step: "apply", reason: reason(e) }); }
  }
  return out;
}
