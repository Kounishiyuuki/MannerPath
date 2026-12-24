// Operator corrections of a report before acceptance (ADR-0023, REPORTS_DB 0012). Local operator tooling and review
// export only; never wired into the public Worker. The reporter's original row in `reports` is never changed: each
// correction is an append-only snapshot of the complete reviewed values, and the newest one is what a review adopts.
import { type Db, sha256Hex } from "../db.ts";
import { withinJapan } from "../geo/japan.ts";
import { ArtifactClaims, validDisplayName } from "./evidence-artifact.ts";

export { DISPLAY_NAME_MAX, validDisplayName } from "./evidence-artifact.ts";

export type CorrectedClaims = ArtifactClaims;

export interface CorrectionValues {
  displayName: string | null;
  latitude: number | null;
  longitude: number | null;
  claims: CorrectedClaims;
}

export interface CorrectionRow extends CorrectionValues {
  operationId: string; reportId: string; correctedBy: string; correctedAt: string; clearedAt: string | null;
}

interface StoredCorrection {
  operation_id: string; report_id: string; display_name: string | null; latitude: number | null; longitude: number | null;
  claim_spot_type: string | null; claim_spot_subtype: string | null; claim_access_type: string | null; claim_access_detail: string | null;
  claim_host_type: string | null; claim_environment: string | null; claim_supports_paper: string | null; claim_supports_heated: string | null;
  corrected_by: string; corrected_at: string; cleared_at: string | null;
}

function fromRow(r: StoredCorrection): CorrectionRow {
  return {
    operationId: r.operation_id, reportId: r.report_id, correctedBy: r.corrected_by, correctedAt: r.corrected_at, clearedAt: r.cleared_at,
    displayName: r.display_name, latitude: r.latitude, longitude: r.longitude,
    claims: {
      spotType: r.claim_spot_type, spotSubtype: r.claim_spot_subtype, accessType: r.claim_access_type, accessDetail: r.claim_access_detail,
      hostType: r.claim_host_type, environment: r.claim_environment, supportsPaper: r.claim_supports_paper, supportsHeated: r.claim_supports_heated,
    } as CorrectedClaims,
  };
}

/** Every correction of a report, oldest first: the change history the operator sees. */
export async function listCorrections(db: Db, reportId: string): Promise<CorrectionRow[]> {
  const { results } = await db.prepare(
    "SELECT * FROM report_corrections WHERE report_id = ? ORDER BY corrected_at, rowid",
  ).bind(reportId).all<StoredCorrection>();
  return results.map(fromRow);
}

/** The values a review adopts for a report: its newest uncleared correction, or null when it was never corrected. */
export async function effectiveCorrection(db: Db, reportId: string): Promise<CorrectionRow | null> {
  const row = await db.prepare(
    "SELECT * FROM report_corrections WHERE report_id = ? AND cleared_at IS NULL ORDER BY corrected_at DESC, rowid DESC LIMIT 1",
  ).bind(reportId).first<StoredCorrection>();
  return row ? fromRow(row) : null;
}

export class CorrectionError extends Error {
  code: string;
  status: number;
  constructor(code: string, status: number) { super(code); this.code = code; this.status = status; }
}

/**
 * Checks a correction's values. Throws `invalidCorrection` for anything the 0012 CHECKs or the community release would
 * refuse later, so the operator sees the problem at the form and not at publication.
 */
export function assertCorrectionValues(v: CorrectionValues): void {
  const claims = ArtifactClaims.safeParse(v.claims);
  const pin = v.latitude !== null || v.longitude !== null;
  if (!claims.success
    || (v.displayName !== null && (typeof v.displayName !== "string" || !validDisplayName(v.displayName)))
    || (pin && (typeof v.latitude !== "number" || typeof v.longitude !== "number" || !Number.isFinite(v.latitude) || !Number.isFinite(v.longitude)
      || !withinJapan(v.latitude, v.longitude)))
    || (claims.data.accessDetail !== null && claims.data.accessType !== "facilityOnly")) {
    throw new CorrectionError("invalidCorrection", 400);
  }
}

export interface CorrectionInput extends CorrectionValues {
  reportId: string; operationId: string; correctedBy: string; at: string;
}

export async function correctionHash(input: CorrectionInput, expectedVersion: string): Promise<string> {
  const c = input.claims;
  return sha256Hex(JSON.stringify(["correction", input.reportId, input.displayName, input.latitude, input.longitude, c.spotType, c.spotSubtype,
    c.accessType, c.accessDetail, c.hostType, c.environment, c.supportsPaper, c.supportsHeated, input.correctedBy, expectedVersion]));
}
