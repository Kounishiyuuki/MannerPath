# ADR-0025 — Carrying reviewed community spots through ID-preserving promotion

Status: **Accepted** (2026-12-25, option A). Implemented in DATA_DB migration 0036; not yet applied to production.

## Context

The approved path for a reported new place (ADR-0014, ADR-0023, `publish-accepted`) runs in four stages:
1. REPORTS_DB: review, independence and an operator-reviewed name, pin and claims.
2. Export: a sanitized, content-addressed artifact. It holds no reporter free text, and the reporter's `hostName`
   never crosses into it (ADR-0023).
3. Local canonical DATA_DB: import and apply.
4. Promotion.

Production DATA_DB is a promoted v4 GREEN that is sealed. It is extended only by `promotion:id-preserving`, which
rebuilds a fresh pipeline database from reviewed fixtures and keeps the live spot IDs.

That tool cannot carry community spots:
- **No input path.** It ingests only `LIVE_SOURCES` and `ADDITIVE_SOURCES` fixtures, so an applied community spot
  never reaches GREEN.
- **Every later rebuild refuses.** Once a community spot is live, the next snapshot carries
  `mannerpath-community-reports`. The tool then refuses: "no reviewed fixture to rebuild from"
  (`promotion-id-preserving.ts:140`).
- **No inputs to replay from.** DATA_DB keeps only the artifact digest. `community_artifact_ledger` stores
  `artifact_sha256`, not the artifact bytes. A rebuild therefore cannot replay the import and apply steps from the
  snapshot alone.
- **Hold state is not replayed.** Operator holds (`operator-hold.ts`, ADR-0024) live only in the canonical DB, so a
  rebuild from fixtures has nothing to replay them from.

Today no community spot is published in production, so nothing is broken yet. The first community publication would
make every following promotion impossible.

## Decision

Treat each applied community artifact as the community source's **reviewed fixture**, and replay it inside the
existing ID-preserving rebuild. Add no new service, Worker route or paid feature.

1. **Durable artifact archive.** The bytes of every applied artifact are kept where the rebuild can read them, keyed by
   SHA-256 (options in §4).
2. **Replay in the rebuild.** After the fixture sources are re-ingested:
   - **Import.** Re-import each artifact the snapshot ledger lists, in ledger order, through `importCommunityArtifact`.
     It is refused unless the bytes hash to the ledger digest.
   - **Apply.** Apply each application through `applyCommunityApplication` with a `newSpotId` hook that returns the
     snapshot's spot ID for that application (the same technique the fixture sources use).
   - **Effects.** Effects, absences and upgrades are a later step; until then the rebuild fails closed on them.
3. **Holds survive.** Every active operator hold (`spot-hold`) in the snapshot is re-recorded with its original
   `operationId` before tiles are published. A held spot stays absent, and only an explicit `spot-lift` changes that.
4. **New publications.** `publish-accepted` runs as the rebuild's community step and gets fresh IDs. Each new spot must
   be declared, the 25 m duplicate check of the apply step stays, and no spot from another source may appear.
5. **The existing gates stay.** The output is kept only if every live published spot keeps its ID, tile and
   byte-identical public entry, and every held spot is still absent. After that, build → verify → apply-local →
   prepare-import → verify-import-plan run unchanged.

What gets published comes from the artifact. That covers the operator-reviewed name, pin and claims, the evidence tier
and the terms version. Report free text and submitter material are never published, because they are not in the
artifact. Minimizing REPORTS_DB at 90 days does not affect the archive, because the archive holds no report content.

## Implementation (option A)

**Table `community_publication_archive` (DATA_DB migration 0036).** One row per applied new-spot application:

| Column | Holds |
| --- | --- |
| `application_id`, `spot_id` | the reviewed application and the canonical spot it became (both unique) |
| `artifact_json`, `artifact_sha256` | the sanitized artifact and its own `contentSha256` |
| `release_content_sha256` | the community release it produced |
| `applied_at` | when it was applied (the replay re-applies at that time) |
| `hold_*`, `hold_history_json` | the active operator hold, if any, and every lifted hold |
| `scrubbed_at`, `scrubbed_by` | set when the content was removed for personal information (see below) |

- Rows are never deleted. Only the hold columns change, and only through `spot-hold` / `spot-lift` in their own batch.
- No column references `spots`, so a held spot's row survives a bundle that omits the spot.
- It joins the three empty-target bootstrap guards.

**What is stored, against the privacy policy and report terms.** The artifact is the operator's review decision, not
the report:

- **Never in it:** note, reporter-typed host name, hours note, submitter key, install or device data, photo, observation
  date.
- **In it:** the operator-confirmed name, pin and claims, the evidence tier, the terms version and report IDs. The report
  IDs already sit in the community `source_records` of DATA_DB.
- **Refused:** an artifact with an evidence pin other than the adopted one, so that no unpublished location outlives
  the 90-day minimization.
- **Where it goes:** DATA_DB and promotion bundles, which are internal. The table never reaches a tile, the public API
  or the repository.

**Write path.** `publish-accepted` archives each application right after applying it. "Finished" means archived. A run
that stopped between the apply and the archive resumes, and an archived application is never published twice, even
on a rebuilt database.

**Bundle.** The v4/v3 additive bundle carries the archive rows of every community release it carries. The export
refuses when a community release has no archive row.

**Rebuild (`promotion-id-preserving.ts`).**

1. Read the archive. Refuse unless every applied community release has exactly one row, and every row names a
   release.
2. Re-open each artifact. Refuse if its digest or application ID differs.
3. Re-import and re-apply each artifact at `applied_at` with its archived spot ID. The rebuilt release must have the
   archived `content_sha256`.
4. Re-record each archived hold with its own operation, reason, operator and time.
5. Run an optional community step (publish-accepted, hold or lift) on the rebuilt database. It declares what it
   added, held or lifted, and the output checks hold it to that:
   - every live entry is byte-identical;
   - a held spot is absent until a declared lift;
   - a new community spot must be declared.

Any refusal leaves no output. Effects, absences and evidence upgrades on community spots are not replayed yet. A
snapshot that has them makes the rebuild fail closed: the changed entry no longer matches.

**Free plan impact.** Each application adds one row, about 2 KB of JSON. Writes are one row per publication and one
update per hold or lift. The bundle gains one read of the table, and the rebuild runs locally. This is negligible
against D1 Free's 5 GB storage and daily read and write limits, and it adds no Worker CPU because no request path reads
the table.

**Regression test.** `test/community-promotion-rebuild.test.ts` covers this flow:

1. report → independent check → correction → acceptance
2. → canonical apply → promotion → map listing
3. → ordinary source update (the spot keeps its ID and exact entry; no duplicate)
4. → hold → rebuild with another source (still held)
5. → 90-day minimization → lift (the same entry is back)
6. → corrupted archive (refused, no output)

## Personal information found after publication (scrub)

A normal hold keeps the archived listing so that a lift can republish it. A hold for personal information can go one
step further, because the problem may be in the name, the pin or any attribute.

**What the scrub does.** It runs only on a spot already held with reason `personalInformation`, during the next
rebuild: `reports:publish --apply --holds-only --expect-added 0 --scrub <spotId>`.

- The archive row loses `artifact_json`, so the name, pin, claims and report IDs are gone.
- The spot, its community release and its records are not rebuilt, so none of them reaches the new GREEN.
- The row keeps the IDs, both SHA-256 digests (the audit still proves which reviewed artifact it was), the hold, the
  hold history, and `scrubbed_at` / `scrubbed_by`.
- The row is frozen by a trigger. The hold cannot be lifted, and the review is never published again.

**Why everything, not a chosen field.** While the spot is held, nothing of it is needed. Removing everything leaves no
judgement call about which field was harmful. Republication goes through the existing correction path instead: the
operator corrects the report in the admin tool, and the place comes back as a new review and a new spot ID once the
problem is gone. The old ID stays reserved and is never reused.

**REPORTS_DB.** Run `reports:moderate -- redact-report <reportId> <reportId>` (ADR-0024) for the reports behind the
spot. That applies the 90-day minimization early.

**Copies outside the live databases.** These copies are minimized in SQL, not erased, as report terms §6 and §8
already say:

| Copy | What to do |
| --- | --- |
| The previous GREEN (kept for rollback) | Delete it once the scrubbed GREEN is accepted and rollback is no longer needed (maintainer, Tier 3). |
| D1 Time Travel of the live DB and REPORTS_DB | The history expires on its own (7 days on the Free plan). Do not restore a point before the scrub. If a restore is unavoidable, scrub again. |
| Snapshots, bundles and work directories from earlier runs | Delete them (they are outside the repository by rule). |
| Backups the operator made | Delete them, or keep them only under the same restriction. |

**Terms and privacy policy.** Report terms §8 (individual non-publication, republication after correction) and §6
("minimized in SQL, not erased from restore history") already cover this. The privacy policy's 90-day minimization
and early minimization on request match it too. No text change is needed.

## Consequences

- Fixture sources rebuild as today, so official data cannot be damaged. A changed fixture is still refused by digest.
- A community spot keeps its ID across every later promotion, including ordinary source updates.
- A lost or altered archive row makes the rebuild refuse (fail closed). It never drops a live spot silently.
- `reports:publish` (the one-command flow, `ONE_COMMAND_PUBLISH_DESIGN.md`) becomes possible on top of this.
- Migration 0036 must reach production DATA_DB before the first community publication. The maintainer applies it
  separately.

## Options considered

| Option | Verdict |
| --- | --- |
| A. A DATA_DB table (one migration) | **Chosen.** The snapshot stays self-sufficient for recovery. |
| B. A private archive outside the repo | Depends on operator backups; losing it blocks promotion |
| C. Commit to the repository | Not acceptable: report IDs and evidence metadata would become public |

Exporting production DATA_DB for a rebuild uses the maintainer's own Wrangler login. No new token is created.
