// ADR-0025: the archive that lets an ID-preserving rebuild re-create a published community spot under the same ID,
// with its hold, from the database alone (migration 0036). Written when a new-spot application is applied with its
// artifact bytes in hand (publish-accepted), and replayed by scripts/promotion-id-preserving.ts.
import type { Db } from "../db.ts";
import { openArtifact } from "../reports/evidence-artifact.ts";

export class CommunityArchiveError extends Error {}

export interface ArchiveRow {
  application_id: string; artifact_sha256: string; artifact_json: string | null; release_content_sha256: string; spot_id: string;
  applied_at: string; hold_operation_id: string | null; hold_reason: string | null; held_by: string | null; held_at: string | null;
  hold_history_json: string;
  scrubbed_at: string | null; scrubbed_by: string | null;
}

/** One lifted hold, as the archive keeps it. */
export interface ArchivedLiftedHold {
  operationId: string; reason: string; heldBy: string; heldAt: string; liftedBy: string; liftedAt: string; basis: string;
}

/**
 * Everything the archive requires that is known before the apply: the artifact opens (shape and digest), is this
 * new-spot review, keeps no pin but the adopted one, and is the artifact the importer took. Run before applying, so a
 * recovery apply never leaves an applied application that cannot be archived.
 */
export async function assertArchivable(db: Db, opts: { applicationId: string; artifactBytes: Uint8Array }): Promise<{ sha256: string }> {
  const opened = await openArtifact(opts.artifactBytes);
  if (!opened.ok) throw new CommunityArchiveError(`archive: artifact refused (${opened.reason})`);
  const { content, sha256 } = opened.artifact;
  if (content.review.kind !== "newSpot" || content.review.reviewId !== opts.applicationId) {
    throw new CommunityArchiveError(`archive: artifact is not the new-spot review ${opts.applicationId}`);
  }
  const adopted = content.evidence.find((e) => e.reportId === content.review.locationReportId);
  if (!adopted || content.evidence.some((e) => e.latitude !== null && (e.latitude !== adopted.latitude || e.longitude !== adopted.longitude))) {
    throw new CommunityArchiveError("archive: an evidence pin other than the adopted one would be kept beyond minimization; not archived");
  }
  // The archived artifact is the one the importer accepted for this review (ADR-0014), never another valid one.
  const ledger = await db.prepare("SELECT artifact_sha256 FROM community_artifact_ledger WHERE review_id = ?")
    .bind(opts.applicationId).first<{ artifact_sha256: string }>();
  if (ledger?.artifact_sha256 !== sha256) throw new CommunityArchiveError(`archive: ${opts.applicationId} was imported with another artifact`);
  return { sha256 };
}

/**
 * Archives one applied new-spot application. The artifact must open (shape and digest), name this application, and
 * carry no pin but the adopted one: the archive is kept for as long as the spot is listed, so it holds only what the
 * listing already shows. A retry with the same values writes nothing.
 */
export async function archiveAppliedApplication(db: Db, opts: { applicationId: string; artifactBytes: Uint8Array }): Promise<"archived" | "alreadyArchived"> {
  const { sha256 } = await assertArchivable(db, opts);
  const applied = await db.prepare(
    `SELECT a.applied_at, r.content_sha256, sse.spot_id
     FROM community_reconciliation_applications a JOIN source_releases r ON r.release_id = a.release_id
     JOIN source_records sr ON sr.release_id = r.release_id
     JOIN source_record_entities sre ON sre.record_id = sr.record_id AND sre.release_id = sr.release_id
     JOIN spot_source_entities sse ON sse.source_entity_id = sre.source_entity_id
     WHERE a.application_id = ? AND a.state = 'applied'`,
  ).bind(opts.applicationId).first<{ applied_at: string; content_sha256: string; spot_id: string }>();
  if (!applied) throw new CommunityArchiveError(`archive: ${opts.applicationId} is not an applied application with a spot`);
  const existing = await db.prepare("SELECT artifact_sha256, spot_id FROM community_publication_archive WHERE application_id = ?")
    .bind(opts.applicationId).first<{ artifact_sha256: string; spot_id: string }>();
  if (existing) {
    if (existing.artifact_sha256 === sha256 && existing.spot_id === applied.spot_id) return "alreadyArchived";
    throw new CommunityArchiveError(`archive: ${opts.applicationId} is already archived with other values`);
  }
  // A hold placed between the apply and this archive (a run that stopped) is copied in, so the rebuild keeps it.
  await db.prepare(
    `INSERT INTO community_publication_archive (application_id, artifact_sha256, artifact_json, release_content_sha256, spot_id, applied_at,
       hold_operation_id, hold_reason, held_by, held_at, hold_history_json)
     SELECT ?1, ?2, ?3, ?4, ?5, ?6, h.operation_id, h.reason, h.held_by, h.held_at,
       (SELECT json_group_array(json_object('operationId', operation_id, 'reason', reason, 'heldBy', held_by, 'heldAt', held_at,
          'liftedBy', lifted_by, 'liftedAt', lifted_at, 'basis', lift_basis))
        FROM (SELECT * FROM operator_spot_holds WHERE spot_id = ?5 AND lifted_at IS NOT NULL ORDER BY hold_id))
     FROM (SELECT 1) LEFT JOIN operator_spot_holds h ON h.spot_id = ?5 AND h.lifted_at IS NULL`,
  ).bind(opts.applicationId, sha256, new TextDecoder().decode(opts.artifactBytes), applied.content_sha256, applied.spot_id, applied.applied_at).run();
  return "archived";
}

/** Every archived row, oldest application first: the rebuild's replay order. */
export async function readArchive(db: Db): Promise<ArchiveRow[]> {
  const { results } = await db.prepare("SELECT * FROM community_publication_archive ORDER BY applied_at, application_id").all<ArchiveRow>();
  return results;
}

/** The archived bytes, refused unless they still hash to the archived digest (a damaged row stops the rebuild). */
export async function archivedArtifactBytes(row: ArchiveRow): Promise<Uint8Array> {
  if (row.artifact_json === null) throw new CommunityArchiveError(`archive: ${row.application_id} was scrubbed; it has no content to rebuild`);
  // The digest is the artifact's own contentSha256 (over its canonical content), checked by the importer's opener.
  const bytes = new TextEncoder().encode(row.artifact_json);
  const opened = await openArtifact(bytes);
  if (!opened.ok || opened.artifact.sha256 !== row.artifact_sha256 || opened.artifact.content.review.reviewId !== row.application_id) throw new CommunityArchiveError(`archive: ${row.application_id} no longer matches its SHA-256`);
  return bytes;
}

/** The statement that records a hold on the archived row, for the hold's own batch. Absent row: no change. */
export function archiveHoldStatement(db: Db, h: { spotId: string; operationId: string; reason: string; heldBy: string; heldAt: string }) {
  return db.prepare(
    "UPDATE community_publication_archive SET hold_operation_id = ?, hold_reason = ?, held_by = ?, held_at = ? WHERE spot_id = ?",
  ).bind(h.operationId, h.reason, h.heldBy, h.heldAt, h.spotId);
}

/** The statement that moves exactly this hold into the row's history, for the lift's own batch. */
export function archiveLiftStatement(db: Db, h: { spotId: string; operationId: string; liftedBy: string; liftedAt: string; basis: string }) {
  return db.prepare(
    `UPDATE community_publication_archive SET
       hold_history_json = json_insert(hold_history_json, '$[#]', json_object('operationId', hold_operation_id, 'reason', hold_reason,
         'heldBy', held_by, 'heldAt', held_at, 'liftedBy', ?1, 'liftedAt', ?2, 'basis', ?3)),
       hold_operation_id = NULL, hold_reason = NULL, held_by = NULL, held_at = NULL
     WHERE spot_id = ?4 AND hold_operation_id = ?5`,
  ).bind(h.liftedBy, h.liftedAt, h.basis, h.spotId, h.operationId);
}
