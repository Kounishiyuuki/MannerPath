# reports:publish — publishing accepted new places in one command

The maintainer runs this, from their own interactive terminal. Agents and CI are refused. ADR-0025 describes the
archive it relies on, and `services/api/scripts/reports-publish.ts` holds the step details.

## Before

1. DATA_DB migration 0036 is applied in production, in its own release, before the first run.
2. Take a production DATA_DB snapshot as in `ID_PRESERVING_PROMOTION_RUNBOOK.md`, using your own Wrangler login, and
   keep it outside the repository. No new token is needed or created.
3. Keep the work directory outside the repository. Use a new work directory for each run mode and each snapshot.

## Run

```sh
cd services/api   # Node >= 24
# 1. Dry run: writes nothing to REPORTS_DB. It proves the snapshot rebuilds and exports, and prints the count.
npm run reports:publish -- --snapshot <dir>/live.sqlite --work <dir>/publish-dry --decided-by <you> --dry-run \
  --remote --env production --database-id <REPORTS_DB uuid> --confirm-production mannerpath-production-reports
# 2. Apply with that count. You are asked to type "publish <n>" before the first REPORTS_DB write.
npm run reports:publish -- --snapshot <dir>/live.sqlite --work <dir>/publish-apply --decided-by <you> --apply \
  --expect-added <n> --remote --env production --database-id <REPORTS_DB uuid> --confirm-production mannerpath-production-reports
```

The command runs these steps: preflight → pending → rebuild (publish-accepted on the rebuilt database) → bundle (v4
build, verify, apply-local rehearsal) → check (every live entry unchanged, each new place listed, held spots absent) →
plan (prepare-import, verify-import-plan).

It ends by printing the bundle and plan digests. **The GREEN import and switch are not part of the command.** They
stay the separate maintainer step in `ID_PRESERVING_PROMOTION_RUNBOOK.md`, using those digests.

## What the dry run shows

The terminal lists every accepted place in the batch (at most 50 reports) with its fate:

- `publish`: it passes the proposal checks, read only, and is not within 25 m of a listed spot or of another place
  in the batch.
- `left out`: it fails one of those. The reason is printed: within 25 m, or the proposal check's message (for
  example an unknown spot type). Nothing of it is written. Fix it in the admin tool, or reject it.

`audit.json` keeps only the counts (`pending`, `skippedDuplicates`, `refusedByProposal`, `remaining`), never the
list. `--apply` builds the list again from the live queue and publishes only what it lists. Places accepted after the
dry run, or changed since, are therefore re-checked. If the count differs from `--expect-added`, the run stops before
writing anything.

## Hold or lift a published place (report terms §8)

Add `--hold <spotId>:<inaccurate|rightsInfringement|personalInformation|other>:<operationId>` or
`--lift <spotId>:<operationId of the hold>:<correctedAndReviewed|heldInError>` to an `--apply` run. For an urgent
removal, add `--holds-only --expect-added 0`: no accepted report is published, so the queue cannot block the hold.
`--lift` always needs `--holds-only`: the batch preview cannot see a held spot, so a lift never shares a run with new
places. The rebuild still refuses a lifted spot within 25 m of a listed one. The hold runs on the rebuilt database, and the check step confirms the
spot is gone and every other entry is unchanged. The spot leaves the map only at the GREEN import, so for urgent
personal information, schedule the import right away.

## Personal information: hold, then scrub

1. Hold first (urgent; it leaves the map at the GREEN import): `--apply --holds-only --expect-added 0 --hold <spotId>:personalInformation:<operationId>`.
2. Next run, on a snapshot taken after that import: `--apply --holds-only --expect-added 0 --scrub <spotId>`. The
   archived name, pin, claims and report IDs are removed. The spot ID, the digests and the hold stay, and the spot
   can never be lifted. A corrected place comes back as a new report and review.
3. Run `reports:moderate -- redact-report <reportId> <reportId>` for its reports (early 90-day minimization).
4. Handle the old copies as ADR-0025 "Personal information" lists them: the previous GREEN, Time Travel, old
   snapshots, bundles and work directories.

## Failure and re-run

- `<work>/audit.json` records each finished step with its digests: counts and public spot IDs only, never report IDs
  or personal data. A failed step is recorded with its error.
- `--apply` publishes only the reports counted before the confirmation. Reports accepted later wait for the next run.
- Run the same command again to resume. Finished steps are kept, after their files are re-checked. The rebuild is never
  repeated: the new spot IDs and the reviewed bundle stay the ones you import.
- Use a new work directory if the rebuilt input changed, if the pending count no longer matches `--expect-added`, or
  if the snapshot changed. A stopped `--apply` may already have created and exported reviews in REPORTS_DB. That is
  safe: the next run reuses them, and nothing is published until the GREEN import.

## Not covered

- An accepted place within 25 m of a listed spot, or of another place in the batch, is left out before anything is
  written, and counted as `skippedDuplicates`. The operator decides it (reject, or merge as a confirmation).
- Effects, absences and evidence upgrades on community spots are not replayed. No snapshot has them yet. If one does,
  the changed entry no longer matches, and the rebuild is expected to refuse; this is not tested.
