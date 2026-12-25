# ADR-0025 — Carrying reviewed community spots through ID-preserving promotion

Status: **Proposed** (2026-12-25). Not implemented. Needs the maintainer's decision on §4 before any code.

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

## Decision (proposed)

Treat each applied community artifact as the community source's **reviewed fixture**, and replay it inside the
existing ID-preserving rebuild. Add no new service, Worker route or paid feature.

1. **Durable artifact archive.** The bytes of every applied artifact are kept where the rebuild can read them, keyed by
   SHA-256 (options in §4).
2. **Replay in the rebuild.** After the fixture sources are re-ingested:
   - **Import.** Re-import each artifact the snapshot ledger lists, in ledger order, through `importCommunityArtifact`.
     It is refused unless the bytes hash to the ledger digest.
   - **Apply.** Apply each application through `applyCommunityApplication` with a `newSpotId` hook that returns the
     snapshot's spot ID for that application (the same technique the fixture sources use).
   - **Effects.** Apply effects, absences and upgrades the same way, in the snapshot's order.
3. **Holds survive.** Every active operator hold (`spot-hold`) in the snapshot is re-recorded with its original
   `operationId` before tiles are published. A held spot stays absent, and only an explicit `spot-lift` changes that.
4. **New publications.** New ones are added as `--add-community <sha256>...` artifacts with fresh IDs, under the same
   rules as `--add` for fixture sources:
   - the expected count must match;
   - nothing may be within 25 m of a live published spot;
   - no new spot may come from another source.
5. **The existing gates stay.** The output is kept only if every live published spot keeps its ID, tile and
   byte-identical public entry, and every held spot is still absent. After that, build → verify → apply-local →
   prepare-import → verify-import-plan run unchanged.

What gets published comes from the artifact. That covers the operator-reviewed name, pin and claims, the evidence tier
and the terms version. Report free text and submitter material are never published, because they are not in the
artifact. Minimizing REPORTS_DB at 90 days does not affect the archive, because the archive holds no report content.

## Consequences

- Fixture sources rebuild as today, so official data cannot be damaged. A changed fixture is still refused by digest.
- A community spot keeps its ID across every later promotion, including ordinary source updates.
- A lost archive entry makes the rebuild refuse (fail closed). It never drops a live spot silently.
- `reports:publish` (the one-command flow, `ONE_COMMAND_PUBLISH_DESIGN.md`) becomes possible on top of this.

## 4. Decision needed: where the archive lives

| Option | Change | Privacy | Durability |
| --- | --- | --- | --- |
| A. A DATA_DB table `community_artifact_bytes` (one migration) | Production schema migration, applied in its own release before any data promotion (the runbook already separates them) | The artifact has no free text but carries report IDs and evidence fields; DATA_DB is internal, so it stays off the public repo | Travels with every snapshot and Time Travel; recommended |
| B. A private archive outside the repo (operator machine or private storage) | No schema change | Same content, kept privately | Depends on operator backups; losing it blocks promotion |
| C. Commit to the repository | No schema change | **Not acceptable** while the repository is public: report IDs and evidence metadata would be published | — |

Recommendation: **A**. It is the only option that keeps the snapshot self-sufficient for recovery. It needs one
reviewed migration.

## Implementation plan (one PR per step)

1. Archive (per §4), plus the export and publish code that writes it.
2. Replay of imports, applications, effects and holds in `promotion-id-preserving.ts`, plus `--add-community`, with
   regression tests for this sequence:
   report → independent check → correction → acceptance → canonical apply → promotion → tiles → ordinary source
   update → spot kept → hold → rebuild → still held → lift → published again.
3. `reports:publish`: one interactive command that chains the steps above.
   - Dry run first, then one typed production confirmation.
   - It stops at the first failure, resumes by digest, and writes an audit JSON outside the repo.
   - Exporting production DATA_DB needs D1 **Edit** (write) permission according to Cloudflare. The current D1 Read
     token is not enough. Only the maintainer's own Wrangler login, or a separately approved token, may do it.
     No new token is created by this ADR.
