# ADR-0024 — Operator per-spot hold of a community spot, and early redaction of one report

Status: **Accepted (maintainer decision, 2026-12-24)** for the mechanism. Community publication stays gated by
Issue #124 (`COMMUNITY_PUBLICATION = pending`); nothing here approves terms, enables intake or changes production.

Relates to: ADR-0006 (publication gating), ADR-0007 §4 (retention), ADR-0014 (report store, artifact boundary),
ADR-0018 §5 (source-evidence hold, the pattern reused here), ADR-0021 (full erasure, still only proposed),
ADR-0023, `docs/legal/REPORT_TERMS_CANDIDATE.md` §6 and §8.

## 1. Context

Report terms §8 (D6) promise that an error, a rights problem or personal information found in a published user-report
place is investigated and the place corrected or unpublished, and that a deletion request is honoured. Before this
ADR the operator could only withdraw a place before it was applied, or suspend the whole community source. The report
store minimized a report only on the 90-day schedule.

## 2. Decision

1. **Per-spot hold (DATA_DB 0035 `operator_spot_holds`).** The operator holds one spot whose existence evidence is a
   user report: `reports:moderate -- spot-hold <spotId> <reason> <heldBy> <operationId> <spotId again>`. Reasons are
   a closed list (`inaccurate`, `rightsInfringement`, `personalInformation`, `other`); free text is never stored. The
   row records the spot, reason, operator, time and operation id. Official-source spots are refused (they use
   `source:hold`, ADR-0018).
2. **Fail closed, one batch.** The membership delete, the hold row and every tile rewrite commit together. The spot
   stays out of every later republish, re-import and re-apply (a trigger on `tile_snapshot_spots` refuses it). No
   canonical column of the spot changes; other spots are untouched.
3. **Promotion only.** Holds stay in the origin database and never travel in a bundle. A held spot is not in a tile,
   so the next promotion (`docs/OPERATIONS.md`) drops it from staging/production.
4. **Idempotent and auditable.** A retry with the same `operationId` for the same spot and reason is `alreadyApplied`;
   any other reuse, or a second hold on a held spot, is refused. Rows are append-only; the only update is one lift
   (`spot-lift <spotId> <operationId> <correctedAndReviewed|heldInError> <liftedBy>`), which republishes. The lift names the
   hold it releases and is pinned to that row, so a stale lift can never release a newer hold. Rows are never deleted.
5. **Early redaction of one report.** `reports:moderate -- redact-report <reportId> <reportId again>` runs exactly the
   90-day minimization statement for that report now (`redactReportNow`, shared with retention): personal fields
   become NULL, the receipt retires, and the 0012 trigger clears its corrections. It needs no migration. Full erasure
   (ADR-0021) stays unimplemented and is not promised.

## 3. Consequences

- The terms can state what the operator can actually do; no new admin system or paid service.
- Who ran an early redaction is not stored in the report store (the row keeps only `redacted_at`); the operator keeps
  it in the private support record of the request.
- The new table is added to every promotion bootstrap guard (0035), as 0033 did.
