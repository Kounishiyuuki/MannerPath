// POST /v1/reports request and response (docs/API.md, ADR-0007).
// The request schema is the payload-minimization boundary: it is strict, so a field nobody
// reviewed is rejected rather than silently ignored, and every optional field is allowed only for
// the report types that need it.
//
// Two request versions exist, and a deployment accepts exactly one of them (ADR-0007 §6):
//   - schemaVersion 1: the unattested report, accepted only where attestation is disabled;
//   - schemaVersion 3: the attested submission, accepted only where App Attest is required. Its
//     envelope carries the report payload as exact bytes (base64) plus the App Attest assertion
//     over those bytes; the payload decodes to the v1 fields with schemaVersion 3 plus the required,
//     signed idempotencyKey. Version 2 (the same without the key) is no longer accepted anywhere.

import { z } from "zod";
import { SPOT_ID } from "../spot-id.ts";
import type { AttestationConfig } from "./attestation.ts";
import { TERMS_VERSION } from "./terms.ts";

/** The unattested report request (and response) version. */
export const REPORT_SCHEMA_VERSION = 1;
/** The attested report submission (and response) version. 3 adds the signed idempotencyKey. */
export const ATTESTED_REPORT_SCHEMA_VERSION = 3;

/** One report draft's idempotency key: 32 CSPRNG bytes as lowercase hex, generated per draft, never per device. */
export const IDEMPOTENCY_KEY = /^[0-9a-f]{64}$/;

/**
 * The closed range of report request versions a deployment accepts, which /v1/config publishes.
 * It is one version wide on purpose: a required deployment cannot accept an unattested v1 report,
 * and a disabled one has nothing to verify a v3 assertion against in a way that means anything.
 */
export function reportSchemaRange(config: AttestationConfig): { minimum: number; current: number } {
  const version = config.kind === "disabled" ? REPORT_SCHEMA_VERSION : ATTESTED_REPORT_SCHEMA_VERSION;
  return { minimum: version, current: version };
}

export const REPORT_TYPES = [
  "exists", "missing", "moved", "hoursChanged",
  "tobaccoTypeChanged", "accessChanged", "prohibited", "other",
  // ADR-0013 existing-spot findings. Stored as report_type `other` plus `finding` (migration 0024), because the
  // populated report_type CHECK cannot be widened; on the wire they are first-class types.
  "notFound", "removed", "typeChanged",
] as const;
export type ReportType = (typeof REPORT_TYPES)[number];

/** Wire type -> stored (report_type, finding). Every other type is stored as itself with no finding. */
export const FINDING_TYPES = { notFound: "notFound", removed: "removed", typeChanged: "wrongType" } as const;
export type Finding = (typeof FINDING_TYPES)[keyof typeof FINDING_TYPES];

export function storedReportType(type: ReportType): { reportType: string; finding: Finding | null } {
  return Object.hasOwn(FINDING_TYPES, type)
    ? { reportType: "other", finding: FINDING_TYPES[type as keyof typeof FINDING_TYPES] }
    : { reportType: type, finding: null };
}

/** Report types that carry a proposed location; every other type must not send one. */
export const LOCATION_REPORT_TYPES: readonly string[] = ["missing", "moved"];

export const REPORT_NOTE_MAX = 280;
/** Report payloads larger than this are rejected before parsing (ADR-0007 §5): the v1 body, or the decoded v2 payload. */
export const REPORT_BODY_MAX_BYTES = 4096;
/**
 * A v2 envelope: the base64 payload (≤ 5464 characters for 4096 bytes) plus an assertion (a few
 * hundred bytes) and fixed fields. Larger envelopes are rejected before parsing.
 */
export const REPORT_SUBMISSION_MAX_BYTES = 8192;

export const REPORT_ID = /^rp_[0-9A-HJKMNP-TV-Z]{26}$/;

const proposedLocation = z.object({
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
}).strict();

export const CLAIM_HOST_NAME_MAX = 80;
export const CLAIM_HOURS_NOTE_MAX = 120;

/**
 * What a new-spot (`missing`) report states about the place (ADR-0012). Required on every `missing` report, with a
 * stated `spotType` (not `unknown`) and a non-blank `hostName`. Every other member is optional and
 * means "not stated". The host type is where the place is (a convenience store, a café) — never evidence that
 * smoking is permitted there; the report itself is that claim. There is no staff-only/private access value:
 * such a place is not a public search result and must not be reported as one.
 */
const NewSpotClaimFields = {
  spotType: z.enum(["designatedOutdoorArea", "publicSmokingRoom", "facilitySmokingRoom", "ashtray", "smokingPermittedVenue", "unknown"]),
  spotSubtype: z.enum(["smokingCorner", "tobaccoShopSmokingSpace"]),
  accessType: z.enum(["public", "customerOnly", "facilityOnly", "unknown"]),
  accessDetail: z.enum(["ticketedUsersOnly"]),
  supportsPaper: z.enum(["yes", "no", "unknown"]),
  supportsHeated: z.enum(["yes", "no", "unknown"]),
};

/** Non-empty after trimming: a name of only spaces does not identify a place. */
const requiredName = (max: number) => z.string().min(1).max(max).refine((s) => s.trim().length > 0, "must not be blank");

export const NewSpotClaim = z.object({
  // A new place must say what kind of smoking place it is: `unknown` stays valid only for corrections.
  spotType: NewSpotClaimFields.spotType.exclude(["unknown"]),
  spotSubtype: NewSpotClaimFields.spotSubtype.optional(),
  accessType: NewSpotClaimFields.accessType.optional(),
  accessDetail: NewSpotClaimFields.accessDetail.optional(),
  hostType: z.enum(["municipality", "station", "airport", "commercialBuilding", "convenienceStore", "tobaccoShop", "restaurantOrCafe", "other", "unknown"]).optional(),
  environment: z.enum(["indoor", "outdoor", "covered", "unknown"]).optional(),
  supportsPaper: NewSpotClaimFields.supportsPaper.optional(),
  supportsHeated: NewSpotClaimFields.supportsHeated.optional(),
  // Free text, personal content like `note`: shown to a reviewer, minimized after 90 days, never published as sent.
  // Required so a reviewer can identify the place; an informal name ("駅東口の喫煙所") is enough.
  hostName: requiredName(CLAIM_HOST_NAME_MAX),
  hoursNote: z.string().min(1).max(CLAIM_HOURS_NOTE_MAX).optional(),
}).strict().superRefine((c, ctx) => {
  if (c.accessDetail !== undefined && c.accessType !== "facilityOnly") {
    ctx.addIssue({ code: "custom", path: ["accessDetail"], message: "ticketedUsersOnly refines facilityOnly" });
  }
});

/**
 * The pre-v1.1 (10) new-place claim: `unknown` and a missing name were valid. Used only to recognise a retry of a
 * report stored before the requirement, so its receipt can still be answered; it never creates a report.
 */
const LegacyNewSpotClaim = z.object({
  ...NewSpotClaim.def.shape,
  spotType: NewSpotClaimFields.spotType,
  hostName: z.string().min(1).max(CLAIM_HOST_NAME_MAX).optional(),
}).strict();

const SPOT_TYPE = NewSpotClaimFields.spotType;

/**
 * ADR-0013 correction claims: what an existing-spot report proposes instead. Each is a proposal for a reviewer; no
 * canonical field is ever written from it. Only the categorical values exist here — no free text.
 */
export const TypeCorrectionClaim = z.object({
  spotType: SPOT_TYPE,
  spotSubtype: NewSpotClaimFields.spotSubtype.optional(),
}).strict().superRefine((c, ctx) => {
  if (c.spotSubtype !== undefined && c.spotType === "unknown") {
    ctx.addIssue({ code: "custom", path: ["spotSubtype"], message: "a subtype refines a stated spot type" });
  }
});
export const AccessCorrectionClaim = z.object({
  accessType: NewSpotClaimFields.accessType,
  accessDetail: NewSpotClaimFields.accessDetail.optional(),
}).strict().superRefine((c, ctx) => {
  if (c.accessDetail !== undefined && c.accessType !== "facilityOnly") {
    ctx.addIssue({ code: "custom", path: ["accessDetail"], message: "ticketedUsersOnly refines facilityOnly" });
  }
});
export const TobaccoCorrectionClaim = z.object({
  supportsPaper: NewSpotClaimFields.supportsPaper.optional(),
  supportsHeated: NewSpotClaimFields.supportsHeated.optional(),
}).strict();

/** Which claim schema each report type accepts; a type absent here accepts no claim. */
const CLAIM_SCHEMAS: Partial<Record<ReportType, z.ZodType>> = {
  missing: NewSpotClaim,
  typeChanged: TypeCorrectionClaim,
  accessChanged: AccessCorrectionClaim,
  tobaccoTypeChanged: TobaccoCorrectionClaim,
};

const reportFields = <V extends number>(version: V, idempotent = false, legacyNewPlace = false) => z.object({
  schemaVersion: z.literal(version),
  ...(idempotent ? { idempotencyKey: z.string().regex(IDEMPOTENCY_KEY) } : {}),
  type: z.enum(REPORT_TYPES),
  spotId: z.string().regex(SPOT_ID).optional(),
  // The map pin being proposed, not the device's position (docs/API.md, ADR-0007 §3).
  proposedLocation: proposedLocation.optional(),
  // Day precision by contract, and a real calendar date: z.iso.date() rejects both a finer
  // timestamp and an impossible day such as 2026-02-31 or 2026-19-39 (leap years included).
  observedOn: z.iso.date().optional(),
  note: z.string().min(1).max(REPORT_NOTE_MAX).optional(),
  // Client-generated per install, used only to derive the hashed abuse key. Never stored as sent.
  installId: z.string().regex(/^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/),
  // The report terms version the submitter explicitly accepted before sending (Issue #124). Inside the payload,
  // so a v2 assertion signs it. Optional for compatibility: a report without it is stored without consent and is
  // never a basis for community publication. When present it must be the deployment's current version.
  acceptedTermsVersion: z.string().regex(TERMS_VERSION).optional(),
  // ADR-0012: what a `missing` report states about the new place. Required for `missing` (checked below); absent for
  // other types unless a correction below accepts one.
  // ADR-0013: the correction a typeChanged / accessChanged / tobaccoTypeChanged report proposes. Validated per type
  // below; the union only names the shapes that exist.
  claim: z.union([legacyNewPlace ? LegacyNewSpotClaim : NewSpotClaim, TypeCorrectionClaim, AccessCorrectionClaim, TobaccoCorrectionClaim]).optional(),
  // No `attestation` field: v1 is the unattested version, and in v2 attestation material travels
  // in the envelope, outside the signed payload (ADR-0007 §6).
}).strict().superRefine((r, ctx) => {
  const needsLocation = LOCATION_REPORT_TYPES.includes(r.type);
  if (r.type === "missing" && r.spotId !== undefined) {
    ctx.addIssue({ code: "custom", path: ["spotId"], message: "a missing report proposes a spot that has no id yet" });
  }
  if (r.type !== "missing" && r.spotId === undefined) {
    ctx.addIssue({ code: "custom", path: ["spotId"], message: "required for this report type" });
  }
  if (needsLocation && r.proposedLocation === undefined) {
    ctx.addIssue({ code: "custom", path: ["proposedLocation"], message: "required for this report type" });
  }
  if (!needsLocation && r.proposedLocation !== undefined) {
    ctx.addIssue({ code: "custom", path: ["proposedLocation"], message: "not accepted for this report type" });
  }
  if (!legacyNewPlace && r.type === "missing" && r.claim === undefined) {
    ctx.addIssue({ code: "custom", path: ["claim"], message: "required for a new place" });
  }
  if (r.claim !== undefined) {
    const schema = legacyNewPlace && r.type === "missing" ? LegacyNewSpotClaim : CLAIM_SCHEMAS[r.type];
    if (schema === undefined) {
      ctx.addIssue({ code: "custom", path: ["claim"], message: "not accepted for this report type" });
    } else {
      for (const issue of schema.safeParse(r.claim).error?.issues ?? []) {
        ctx.addIssue({ code: "custom", path: ["claim", ...issue.path.map(String)], message: issue.message });
      }
    }
  }
});

export const ReportRequestV1 = reportFields(REPORT_SCHEMA_VERSION);
/**
 * The decoded payload of a v3 submission: the v1 fields, versioned 3 so the signed bytes say which protocol they
 * belong to, plus the draft's idempotency key. The key is inside the signed bytes, so an assertion authorizes exactly
 * one draft's identity.
 */
export const ReportPayloadV3 = reportFields(ATTESTED_REPORT_SCHEMA_VERSION, true);
/** Receipt lookup only: a retry of a v3 report stored before the new-place requirements (src/app.ts). */
export const ReportPayloadV3Legacy = reportFields(ATTESTED_REPORT_SCHEMA_VERSION, true, true);

/** Canonical standard base64 is re-checked byte-exactly when decoded (src/attest/bytes.ts). */
const base64 = (maxLength: number) => z.string().min(4).max(maxLength).regex(/^[A-Za-z0-9+/]+={0,2}$/);

export const ReportSubmissionV3 = z.object({
  schemaVersion: z.literal(ATTESTED_REPORT_SCHEMA_VERSION),
  // The exact UTF-8 JSON bytes of a ReportPayloadV3, base64. These bytes — not a re-serialization
  // of them — are what the assertion binds (src/attest/binding.ts).
  payload: base64(Math.ceil(REPORT_BODY_MAX_BYTES / 3) * 4),
  attestation: z.object({
    keyId: base64(44),
    challenge: base64(44),
    assertion: base64(2048),
  }).strict(),
}).strict();

const accepted = <V extends number>(version: V) => z.object({
  schemaVersion: z.literal(version),
  reportId: z.string().regex(REPORT_ID),
  // Always pending: acceptance is a later human decision, never a response to a submission.
  state: z.literal("pending"),
  receivedAt: z.string().regex(/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$/),
}).strict();

export const ReportAcceptedV1 = accepted(REPORT_SCHEMA_VERSION);
export const ReportAcceptedV3 = accepted(ATTESTED_REPORT_SCHEMA_VERSION);

export type ReportRequestV1 = z.infer<typeof ReportRequestV1>;
export type ReportPayloadV3 = z.infer<typeof ReportPayloadV3> & { idempotencyKey: string };
export type ReportSubmissionV3 = z.infer<typeof ReportSubmissionV3>;
export type ReportAcceptedV1 = z.infer<typeof ReportAcceptedV1>;
export type ReportAcceptedV3 = z.infer<typeof ReportAcceptedV3>;

/**
 * Issue paths and codes only. A validation message must never echo a submitted value, because an
 * error string is a log line waiting to happen (ADR-0007 §7).
 */
export function validationDetail(error: z.ZodError): string {
  const seen = new Set<string>();
  for (const issue of error.issues) {
    const path = issue.path.length === 0 ? "(body)" : issue.path.join(".");
    seen.add(`${path}: ${issue.code}`);
  }
  return [...seen].sort().join("; ");
}

/** ~1 m, the precision canonical spot data already carries (ADR-0007 §3). */
export function quantizeCoordinate(value: number): number {
  return Math.round(value * 1e5) / 1e5;
}
