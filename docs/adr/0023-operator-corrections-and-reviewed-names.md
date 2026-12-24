# ADR-0023 — Operator corrections and reviewed names for new places

Status: **Accepted (maintainer decision, 2026-12-24)** for the mechanism. Publication of community data stays gated
by Issue #124 (`COMMUNITY_PUBLICATION = pending`); nothing here enables intake, approves terms or changes production.

Relates to: ADR-0007 (report privacy and retention), ADR-0014 (durable report store and the sealed artifact),
ADR-0012 (tiers), ADR-0021 (erasure), `docs/legal/REPORT_TERMS_CANDIDATE.md`, `docs/LOCAL_MODERATION_ADMIN.md`.

## 1. Context

A reported new place reached canonical data with the reporter's pin and classification exactly as submitted and with
**no name** (`community-adapter.ts`: "a report proposes a place, not a name"). The operator could only accept or
reject, so a slightly wrong pin or category meant rejecting a real place, and every community spot appeared unnamed.
The reporter's free text (`note`, `hostName`, `hoursNote`) is personal content under ADR-0007 and never crosses.
Publishing an accepted place also took six manual commands across two databases.

## 2. Decision

1. **Corrections are separate from the original.** REPORTS_DB 0012 `report_corrections` holds append-only snapshots
   of the complete reviewed values (name, pin, the eight structured claims). The `reports` row is never changed. The
   newest snapshot is what a review adopts; all snapshots are the change history shown in the admin tool.
2. **Corrections only before acceptance.** Allowed while the report is `pending`/`needsInfo`, not queued and not
   minimized (enforced in code and by a 0012 trigger), so an exported artifact can always be reproduced byte for byte.
3. **The reviewed name is operator content, bounded.** `display_name` is what the operator wrote or confirmed after
   checking an official source or the site. The admin tool shows the reporter's `hostName` only as a private
   reference and never prefills the name field with it, so saving a pin or category fix publishes no name. 1–60 characters, no control characters, no `,` `"`. It is the only text that may be
   published, carried as the optional `review.displayName` of a new-spot artifact (absent when there is none, so
   existing artifact bytes are unchanged), stored on the imported application (DATA_DB 0034, immutable), and written
   as the v4 community release column `display_name` with provenance rule `community.reviewedName.v1`.
4. **Minimization.** When a report is redacted (90 days, ADR-0007 §4) a trigger clears every correction value and
   keeps only who corrected when — the same columns-to-NULL redaction, never a delete (the report stream has no
   destructive statements). Full erasure cascades with the report (ADR-0021).
5. **One publication step.** `reports:moderate -- publish-accepted <operator>` runs queue → propose → export → import
   → apply for every accepted new-spot report. Each step was already idempotent; a failed run is simply run again and
   never lists a place twice. Promotion to staging/production remains the separate reviewed promotion.

## 3. Consequences

- The terms candidate must name the reviewed place name among the reviewed facts it licenses (§1 and §4.1 amended in
  the same change); the memo and other free text remain unlicensed and unpublished.
- New migrations (REPORTS_DB 0012, DATA_DB 0034) need their own production migration review before the production
  preflight accepts them (`release/production-migration-review.json`); the preflight refuses them until then.
- Existing guards are unchanged: independent evidence for a new place, App Attest, idempotency, the canonical ledger,
  source blocking while #124 is pending, and promotion verification.
