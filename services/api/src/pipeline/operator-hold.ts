// ADR-0024: the operator's per-spot unpublication of a published community spot (migration 0035, report terms §8).
// One spot at a time, with a reason, the operator and the time recorded; other spots and official sources are never
// touched. Like the source-evidence hold (evidence-hold.ts) every write is one db.batch: the membership delete, the
// hold row (whose triggers re-check the premises) and every tile rewrite commit together or not at all. The local
// canonical database is the origin; production follows only through the existing promotion.
import { type Db, isoSeconds } from "../db.ts";
import { type PublishReport, planTilePublication } from "../tiles/publish.ts";
import { archiveHoldStatement, archiveLiftStatement } from "./community-archive.ts";

export const OPERATOR_SPOT_HOLD_EXECUTOR_VERSION = "operator-spot-hold.v1";
export const OPERATOR_HOLD_REASONS = ["inaccurate", "rightsInfringement", "personalInformation", "other"] as const;
export const OPERATOR_LIFT_BASES = ["correctedAndReviewed", "heldInError"] as const;
export type OperatorHoldReason = (typeof OPERATOR_HOLD_REASONS)[number];
export type OperatorLiftBasis = (typeof OPERATOR_LIFT_BASES)[number];

export class OperatorHoldError extends Error {}

export type OperatorHoldResult =
  | { status: "held"; spotId: string; publish: PublishReport }
  | { status: "alreadyApplied"; spotId: string };

export interface OperatorHoldRow {
  operation_id: string; spot_id: string; reason: string; held_by: string; held_at: string;
  lifted_at: string | null; lifted_by: string | null; lift_basis: string | null;
}

const OPERATION_ID = /^[A-Za-z0-9_-]{8,64}$/;
const ACTOR = /^.{1,64}$/u;

/**
 * Holds one community spot. A retry with the same operationId for the same spot and reason is `alreadyApplied` (no
 * write); the same operationId for anything else, or a second hold on an already held spot, is refused.
 */
export async function holdCommunitySpot(
  db: Db, opts: { spotId: string; reason: OperatorHoldReason; heldBy: string; operationId: string; now: Date },
): Promise<OperatorHoldResult> {
  if (!OPERATOR_HOLD_REASONS.includes(opts.reason)) throw new OperatorHoldError(`operator hold: unknown reason ${opts.reason} (${OPERATOR_HOLD_REASONS.join("|")})`);
  if (!OPERATION_ID.test(opts.operationId)) throw new OperatorHoldError("operator hold: operationId must be 8-64 characters of [A-Za-z0-9_-] (e.g. a UUID)");
  if (!ACTOR.test(opts.heldBy)) throw new OperatorHoldError("operator hold: heldBy must be 1-64 characters");

  // A scrubbed spot (ADR-0025) exists only as its archive row, frozen under its personal-information hold.
  const scrubbed = await db.prepare("SELECT hold_operation_id, hold_reason FROM community_publication_archive WHERE spot_id = ? AND scrubbed_at IS NOT NULL")
    .bind(opts.spotId).first<{ hold_operation_id: string; hold_reason: string }>();
  if (scrubbed) {
    if (scrubbed.hold_operation_id === opts.operationId && scrubbed.hold_reason === opts.reason) return { status: "alreadyApplied", spotId: opts.spotId };
    throw new OperatorHoldError(`operator hold: ${opts.spotId} was scrubbed and stays held (operation ${scrubbed.hold_operation_id})`);
  }
  // A scrubbed spot's operation IDs (active and lifted) live only in its archive row; they stay used for every spot.
  const usedByScrubbed = await db.prepare(
    `SELECT spot_id FROM community_publication_archive WHERE scrubbed_at IS NOT NULL AND (hold_operation_id = ?1
       OR EXISTS (SELECT 1 FROM json_each(hold_history_json) h WHERE json_extract(h.value, '$.operationId') = ?1))`,
  ).bind(opts.operationId).first<{ spot_id: string }>();
  if (usedByScrubbed) throw new OperatorHoldError(`operator hold: operation ${opts.operationId} was used on ${usedByScrubbed.spot_id}; use a new operation id`);
  const previous = await db.prepare("SELECT spot_id, reason FROM operator_spot_holds WHERE operation_id = ?")
    .bind(opts.operationId).first<{ spot_id: string; reason: string }>();
  if (previous) {
    if (previous.spot_id === opts.spotId && previous.reason === opts.reason) return { status: "alreadyApplied", spotId: opts.spotId };
    throw new OperatorHoldError(`operator hold: operation ${opts.operationId} already held ${previous.spot_id} (${previous.reason}); use a new operation id`);
  }
  const spot = await db.prepare(
    `SELECT s.spot_id, s.lifecycle, s.merged_into,
            EXISTS (SELECT 1 FROM spot_field_provenance p JOIN source_records r ON r.record_id = p.record_id
                    JOIN source_releases rel ON rel.release_id = r.release_id JOIN sources src ON src.source_id = rel.source_id
                    WHERE p.spot_id = s.spot_id AND p.field = 'existence' AND src.kind = 'userReport') AS community
     FROM spots s WHERE s.spot_id = ?`,
  ).bind(opts.spotId).first<{ spot_id: string; lifecycle: string; merged_into: string | null; community: number }>();
  if (!spot) throw new OperatorHoldError(`operator hold: no spot ${opts.spotId}`);
  if (spot.community !== 1) throw new OperatorHoldError(`operator hold: ${opts.spotId} is not a user-report spot; official sources are handled by source:hold`);
  const active = await db.prepare("SELECT operation_id FROM operator_spot_holds WHERE spot_id = ? AND lifted_at IS NULL")
    .bind(opts.spotId).first<{ operation_id: string }>();
  if (active) throw new OperatorHoldError(`operator hold: ${opts.spotId} is already held (operation ${active.operation_id})`);

  const now = isoSeconds(opts.now);
  const plan = await planTilePublication(db, { now, pending: { holding: new Set([opts.spotId]) } });
  // Membership first: the hold's premise trigger refuses a spot that is still in a tile.
  await db.batch([
    db.prepare("DELETE FROM tile_snapshot_spots WHERE spot_id = ?").bind(opts.spotId),
    db.prepare(
      `INSERT INTO operator_spot_holds (operation_id, spot_id, reason, executor_version, held_by, held_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
    ).bind(opts.operationId, opts.spotId, opts.reason, OPERATOR_SPOT_HOLD_EXECUTOR_VERSION, opts.heldBy, now),
    // ADR-0025: the archived row carries the hold through promotion, so a rebuild keeps the spot held.
    archiveHoldStatement(db, { spotId: opts.spotId, operationId: opts.operationId, reason: opts.reason, heldBy: opts.heldBy, heldAt: now }),
    ...plan.statements,
  ]);
  return { status: "held", spotId: opts.spotId, publish: plan.report };
}

/**
 * Lifts exactly the hold the operator confirmed (its operationId) and republishes, in one db.batch. The UPDATE is
 * pinned to that hold_id with no `lifted_at IS NULL` filter: if the hold was lifted after it was read (and perhaps a
 * newer hold placed), the 0035 lift-only trigger aborts the whole batch, tile rewrites included, so a stale lift can
 * never release a newer hold. A hold that is already lifted is `alreadyLifted` with no write (an idempotent retry).
 */
export async function liftCommunitySpotHold(
  db: Db, opts: { spotId: string; operationId: string; basis: OperatorLiftBasis; liftedBy: string; now: Date },
): Promise<{ status: "lifted"; spotId: string; publish: PublishReport } | { status: "alreadyLifted"; spotId: string }> {
  if (!OPERATOR_LIFT_BASES.includes(opts.basis)) throw new OperatorHoldError(`operator hold: unknown lift basis ${opts.basis} (${OPERATOR_LIFT_BASES.join("|")})`);
  if (!ACTOR.test(opts.liftedBy)) throw new OperatorHoldError("operator hold: liftedBy must be 1-64 characters");
  if (await db.prepare("SELECT 1 AS n FROM community_publication_archive WHERE spot_id = ? AND scrubbed_at IS NOT NULL").bind(opts.spotId).first()) {
    throw new OperatorHoldError(`operator hold: ${opts.spotId} was scrubbed for personal information; it is never lifted. A corrected place is a new report and review.`);
  }
  const hold = await db.prepare("SELECT hold_id, spot_id, lifted_at FROM operator_spot_holds WHERE operation_id = ?")
    .bind(opts.operationId).first<{ hold_id: number; spot_id: string; lifted_at: string | null }>();
  if (!hold) throw new OperatorHoldError(`operator hold: no hold with operation ${opts.operationId}`);
  if (hold.spot_id !== opts.spotId) throw new OperatorHoldError(`operator hold: operation ${opts.operationId} held ${hold.spot_id}, not ${opts.spotId}`);
  if (hold.lifted_at !== null) return { status: "alreadyLifted", spotId: opts.spotId };
  const now = isoSeconds(opts.now);
  const plan = await planTilePublication(db, { now, pending: { liftingSpotId: opts.spotId } });
  // The lift first: the tile_snapshot_spots trigger refuses a spot whose hold is still active.
  await db.batch([
    db.prepare("UPDATE operator_spot_holds SET lifted_at = ?, lifted_by = ?, lift_basis = ? WHERE hold_id = ?")
      .bind(now, opts.liftedBy, opts.basis, hold.hold_id),
    archiveLiftStatement(db, { spotId: opts.spotId, operationId: opts.operationId, liftedBy: opts.liftedBy, liftedAt: now, basis: opts.basis }),
    ...plan.statements,
  ]);
  return { status: "lifted", spotId: opts.spotId, publish: plan.report };
}

export async function listOperatorHolds(db: Db): Promise<OperatorHoldRow[]> {
  const { results } = await db.prepare(
    "SELECT operation_id, spot_id, reason, held_by, held_at, lifted_at, lifted_by, lift_basis FROM operator_spot_holds ORDER BY hold_id",
  ).all<OperatorHoldRow>();
  return results;
}
