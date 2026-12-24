-- ADR-0024: the operator's per-spot unpublication of a published community (user-report) spot — for an error, a rights
-- problem or personal information found after publication (report terms §8). It is a publication decision on its own
-- axis, like the community holds (0021, 0024) and the source-evidence hold (0033): no canonical column of the spot
-- changes, other spots and official sources are untouched, and the spot leaves publication fail closed.
--
-- Append-only: one active hold per spot, the only update is one reviewed lift, rows are never deleted, so who held and
-- lifted which spot, why and when stays auditable. `operation_id` makes a retried hold idempotent. Holds stay in the
-- origin database and never travel in a promotion bundle (Issue #100): a held spot is not in a tile, so no bundle
-- carries it, and the tile_snapshot_spots trigger below keeps every later republish (re-import, re-apply) from
-- publishing it again until an explicit lift.

CREATE TABLE operator_spot_holds (
  hold_id          INTEGER PRIMARY KEY,
  operation_id     TEXT NOT NULL UNIQUE CHECK (length(operation_id) BETWEEN 8 AND 64),
  spot_id          TEXT NOT NULL REFERENCES spots (spot_id),
  reason           TEXT NOT NULL CHECK (reason IN ('inaccurate', 'rightsInfringement', 'personalInformation', 'other')),
  executor_version TEXT NOT NULL CHECK (executor_version = 'operator-spot-hold.v1'),
  held_by          TEXT NOT NULL CHECK (length(held_by) BETWEEN 1 AND 64),
  held_at          TEXT NOT NULL,
  lifted_at        TEXT,
  lifted_by        TEXT CHECK (lifted_by IS NULL OR length(lifted_by) BETWEEN 1 AND 64),
  -- correctedAndReviewed: the problem was fixed and the place re-reviewed. heldInError: the hold itself was a mistake.
  lift_basis       TEXT CHECK (lift_basis IS NULL OR lift_basis IN ('correctedAndReviewed', 'heldInError')),
  CHECK ((lifted_at IS NULL) = (lifted_by IS NULL) AND (lifted_at IS NULL) = (lift_basis IS NULL))
);

CREATE UNIQUE INDEX operator_spot_holds_one_active ON operator_spot_holds (spot_id) WHERE lifted_at IS NULL;

-- REPLACE conflict resolution deletes the conflicting row without a DELETE trigger; refusing the insert first leaves
-- it nothing to delete (as in 0033).
CREATE TRIGGER operator_spot_holds_append_only
BEFORE INSERT ON operator_spot_holds
WHEN EXISTS (SELECT 1 FROM operator_spot_holds h WHERE h.hold_id = NEW.hold_id OR h.operation_id = NEW.operation_id)
  OR EXISTS (SELECT 1 FROM operator_spot_holds h WHERE h.spot_id = NEW.spot_id AND h.lifted_at IS NULL)
BEGIN
  SELECT RAISE(ABORT, 'operator_spot_holds: append-only; an operation id is never reused and an active hold is never replaced');
END;

-- Only a community spot (its existence evidence comes from the userReport source), already out of every tile (the hold
-- step deletes the membership earlier in its batch), and recorded as active.
CREATE TRIGGER operator_spot_holds_premise
BEFORE INSERT ON operator_spot_holds
WHEN NOT EXISTS (SELECT 1 FROM spot_field_provenance p
                 JOIN source_records r ON r.record_id = p.record_id
                 JOIN source_releases rel ON rel.release_id = r.release_id
                 JOIN sources s ON s.source_id = rel.source_id
                 WHERE p.spot_id = NEW.spot_id AND p.field = 'existence' AND s.kind = 'userReport')
  OR EXISTS (SELECT 1 FROM tile_snapshot_spots t WHERE t.spot_id = NEW.spot_id)
  OR NEW.lifted_at IS NOT NULL
BEGIN
  SELECT RAISE(ABORT, 'operator spot hold: not an unpublished spot whose existence evidence is a user report');
END;

CREATE TRIGGER operator_spot_holds_lift_only
BEFORE UPDATE ON operator_spot_holds
WHEN NEW.hold_id IS NOT OLD.hold_id OR NEW.operation_id IS NOT OLD.operation_id OR NEW.spot_id IS NOT OLD.spot_id
  OR NEW.reason IS NOT OLD.reason OR NEW.executor_version IS NOT OLD.executor_version
  OR NEW.held_by IS NOT OLD.held_by OR NEW.held_at IS NOT OLD.held_at
  OR OLD.lifted_at IS NOT NULL OR NEW.lifted_at IS NULL
BEGIN
  SELECT RAISE(ABORT, 'operator_spot_holds: the only update is one reviewed lift');
END;

CREATE TRIGGER operator_spot_holds_no_delete
BEFORE DELETE ON operator_spot_holds
BEGIN
  SELECT RAISE(ABORT, 'operator_spot_holds: holds are never deleted; lift them');
END;

CREATE TRIGGER tile_snapshot_spots_operator_hold
BEFORE INSERT ON tile_snapshot_spots
WHEN EXISTS (SELECT 1 FROM operator_spot_holds h WHERE h.spot_id = NEW.spot_id AND h.lifted_at IS NULL)
BEGIN
  SELECT RAISE(ABORT, 'tile_snapshot_spots: the spot is held by the operator (operator_spot_holds)');
END;

-- ---------------------------------------------------------------------------------------------------------
-- Empty target: every bootstrap guard names every table, now including 0035's operator_spot_holds (test/promotion-empty-target.test.ts).
DROP TRIGGER promotion_bootstraps_empty_target;
CREATE TRIGGER promotion_bootstraps_empty_target
BEFORE INSERT ON promotion_bootstraps
WHEN EXISTS (SELECT 1 FROM sources)
  OR EXISTS (SELECT 1 FROM source_releases)
  OR EXISTS (SELECT 1 FROM source_records)
  OR EXISTS (SELECT 1 FROM source_record_match_keys)
  OR EXISTS (SELECT 1 FROM source_observations)
  OR EXISTS (SELECT 1 FROM source_entities)
  OR EXISTS (SELECT 1 FROM source_record_entities)
  OR EXISTS (SELECT 1 FROM spots)
  OR EXISTS (SELECT 1 FROM spot_source_entities)
  OR EXISTS (SELECT 1 FROM spot_field_provenance)
  OR EXISTS (SELECT 1 FROM spot_field_attenuations)
  OR EXISTS (SELECT 1 FROM tile_snapshot_parts)
 OR EXISTS (SELECT 1 FROM tile_snapshots)
  OR EXISTS (SELECT 1 FROM tile_snapshot_spots)
  OR EXISTS (SELECT 1 FROM review_items)
  OR EXISTS (SELECT 1 FROM review_decisions)
  OR EXISTS (SELECT 1 FROM review_removal_applications)
  OR EXISTS (SELECT 1 FROM review_removal_resolutions)
  OR EXISTS (SELECT 1 FROM review_match_applications)
  OR EXISTS (SELECT 1 FROM review_relocation_holds)
  OR EXISTS (SELECT 1 FROM review_relocation_applications)
  OR EXISTS (SELECT 1 FROM review_relocation_resolutions)
  OR EXISTS (SELECT 1 FROM reports)
  OR EXISTS (SELECT 1 FROM report_moderation)
  OR EXISTS (SELECT 1 FROM report_rate_windows)
  OR EXISTS (SELECT 1 FROM app_attest_keys)
  OR EXISTS (SELECT 1 FROM app_attest_challenges)
  OR EXISTS (SELECT 1 FROM promotion_bootstraps)
  OR EXISTS (SELECT 1 FROM promotion_bootstrap_completions)
  OR EXISTS (SELECT 1 FROM promotion_review_match_attestations)
  OR EXISTS (SELECT 1 FROM raw_artifacts)
  OR EXISTS (SELECT 1 FROM source_checks)
  OR EXISTS (SELECT 1 FROM source_refresh_candidates)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstraps)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_sources)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_completions)
  OR EXISTS (SELECT 1 FROM cross_source_candidates)
  OR EXISTS (SELECT 1 FROM cross_source_decisions)
  OR EXISTS (SELECT 1 FROM cross_source_merge_applications)
  OR EXISTS (SELECT 1 FROM promotion_cross_source_merge_attestations)
  OR EXISTS (SELECT 1 FROM community_reconciliation_applications)
  OR EXISTS (SELECT 1 FROM community_reconciliation_evidence)
  OR EXISTS (SELECT 1 FROM report_terms_versions)
  OR EXISTS (SELECT 1 FROM community_effect_applications)
  OR EXISTS (SELECT 1 FROM community_effect_evidence)
  OR EXISTS (SELECT 1 FROM community_publication_holds)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_additive_releases)
  OR EXISTS (SELECT 1 FROM derived_coordinate_geocodes)
  OR EXISTS (SELECT 1 FROM derived_coordinate_reviews)
  OR EXISTS (SELECT 1 FROM community_evidence_upgrades)
  OR EXISTS (SELECT 1 FROM community_absence_applications)
  OR EXISTS (SELECT 1 FROM community_absence_evidence)
  OR EXISTS (SELECT 1 FROM community_absence_holds)
  OR EXISTS (SELECT 1 FROM community_artifact_ledger)
  OR EXISTS (SELECT 1 FROM community_evidence_reports)
  OR EXISTS (SELECT 1 FROM promotion_v4_manifests)
  OR EXISTS (SELECT 1 FROM promotion_v4_expected_chunks)
  OR EXISTS (SELECT 1 FROM promotion_v4_expected_tile_parts)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_tiles)
  OR EXISTS (SELECT 1 FROM promotion_v4_applied_chunks)
  OR EXISTS (SELECT 1 FROM promotion_v4_completions)
  OR EXISTS (SELECT 1 FROM promotion_v4_chunk_sessions)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_sources)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_releases)
  OR EXISTS (SELECT 1 FROM area_location_anchors)
  OR EXISTS (SELECT 1 FROM spot_location_anchors)
  OR EXISTS (SELECT 1 FROM area_precision_upgrades)
  OR EXISTS (SELECT 1 FROM area_anchor_relocation_deltas)
  OR EXISTS (SELECT 1 FROM spot_location_authorities)
  OR EXISTS (SELECT 1 FROM area_point_mappings)
  OR EXISTS (SELECT 1 FROM promotion_location_evidence_attestations)
  OR EXISTS (SELECT 1 FROM spot_evidence_holds)
  OR EXISTS (SELECT 1 FROM operator_spot_holds)
BEGIN
  SELECT RAISE(ABORT, 'promotion_bootstraps: a promotion bundle bootstraps only an empty, freshly migrated database');
END;

DROP TRIGGER promotion_multi_bootstraps_empty_target;
CREATE TRIGGER promotion_multi_bootstraps_empty_target
BEFORE INSERT ON promotion_multi_bootstraps
WHEN EXISTS (SELECT 1 FROM sources)
  OR EXISTS (SELECT 1 FROM source_releases)
  OR EXISTS (SELECT 1 FROM source_records)
  OR EXISTS (SELECT 1 FROM source_record_match_keys)
  OR EXISTS (SELECT 1 FROM source_observations)
  OR EXISTS (SELECT 1 FROM source_entities)
  OR EXISTS (SELECT 1 FROM source_record_entities)
  OR EXISTS (SELECT 1 FROM spots)
  OR EXISTS (SELECT 1 FROM spot_source_entities)
  OR EXISTS (SELECT 1 FROM spot_field_provenance)
  OR EXISTS (SELECT 1 FROM spot_field_attenuations)
  OR EXISTS (SELECT 1 FROM tile_snapshot_parts)
 OR EXISTS (SELECT 1 FROM tile_snapshots)
  OR EXISTS (SELECT 1 FROM tile_snapshot_spots)
  OR EXISTS (SELECT 1 FROM review_items)
  OR EXISTS (SELECT 1 FROM review_decisions)
  OR EXISTS (SELECT 1 FROM review_removal_applications)
  OR EXISTS (SELECT 1 FROM review_removal_resolutions)
  OR EXISTS (SELECT 1 FROM review_match_applications)
  OR EXISTS (SELECT 1 FROM review_relocation_holds)
  OR EXISTS (SELECT 1 FROM review_relocation_applications)
  OR EXISTS (SELECT 1 FROM review_relocation_resolutions)
  OR EXISTS (SELECT 1 FROM reports)
  OR EXISTS (SELECT 1 FROM report_moderation)
  OR EXISTS (SELECT 1 FROM report_rate_windows)
  OR EXISTS (SELECT 1 FROM app_attest_keys)
  OR EXISTS (SELECT 1 FROM app_attest_challenges)
  OR EXISTS (SELECT 1 FROM promotion_bootstraps)
  OR EXISTS (SELECT 1 FROM promotion_bootstrap_completions)
  OR EXISTS (SELECT 1 FROM promotion_review_match_attestations)
  OR EXISTS (SELECT 1 FROM raw_artifacts)
  OR EXISTS (SELECT 1 FROM source_checks)
  OR EXISTS (SELECT 1 FROM source_refresh_candidates)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstraps)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_sources)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_completions)
  OR EXISTS (SELECT 1 FROM cross_source_candidates)
  OR EXISTS (SELECT 1 FROM cross_source_decisions)
  OR EXISTS (SELECT 1 FROM cross_source_merge_applications)
  OR EXISTS (SELECT 1 FROM promotion_cross_source_merge_attestations)
  OR EXISTS (SELECT 1 FROM community_reconciliation_applications)
  OR EXISTS (SELECT 1 FROM community_reconciliation_evidence)
  OR EXISTS (SELECT 1 FROM report_terms_versions)
  OR EXISTS (SELECT 1 FROM community_effect_applications)
  OR EXISTS (SELECT 1 FROM community_effect_evidence)
  OR EXISTS (SELECT 1 FROM community_publication_holds)
  OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_additive_releases)
  OR EXISTS (SELECT 1 FROM derived_coordinate_geocodes)
  OR EXISTS (SELECT 1 FROM derived_coordinate_reviews)
  OR EXISTS (SELECT 1 FROM community_evidence_upgrades)
  OR EXISTS (SELECT 1 FROM community_absence_applications)
  OR EXISTS (SELECT 1 FROM community_absence_evidence)
  OR EXISTS (SELECT 1 FROM community_absence_holds)
  OR EXISTS (SELECT 1 FROM community_artifact_ledger)
  OR EXISTS (SELECT 1 FROM community_evidence_reports)
  OR (EXISTS (SELECT 1 FROM promotion_v4_manifests)
  OR EXISTS (SELECT 1 FROM promotion_v4_expected_chunks)
  OR EXISTS (SELECT 1 FROM promotion_v4_expected_tile_parts)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_tiles)
  OR EXISTS (SELECT 1 FROM promotion_v4_applied_chunks)
  OR EXISTS (SELECT 1 FROM promotion_v4_completions)
  OR EXISTS (SELECT 1 FROM promotion_v4_chunk_sessions)
  OR EXISTS (SELECT 1 FROM promotion_v4_expected_sources)
  OR EXISTS (SELECT 1 FROM promotion_v4_expected_releases)) AND NOT EXISTS (
    SELECT 1 FROM promotion_v4_chunk_sessions a
    JOIN promotion_v4_manifests m ON m.id=a.id
    JOIN promotion_v4_expected_chunks e ON e.ordinal=a.ordinal
    WHERE a.id=1 AND a.ordinal=1 AND a.manifest_sha256=m.manifest_sha256 AND a.sha256=e.sha256
      AND NOT EXISTS (SELECT 1 FROM promotion_v4_applied_chunks)
      AND NOT EXISTS (SELECT 1 FROM promotion_v4_completions))
  OR EXISTS (SELECT 1 FROM area_location_anchors)
  OR EXISTS (SELECT 1 FROM spot_location_anchors)
  OR EXISTS (SELECT 1 FROM area_precision_upgrades)
  OR EXISTS (SELECT 1 FROM area_anchor_relocation_deltas)
  OR EXISTS (SELECT 1 FROM spot_location_authorities)
  OR EXISTS (SELECT 1 FROM area_point_mappings)
  OR EXISTS (SELECT 1 FROM promotion_location_evidence_attestations)
  OR EXISTS (SELECT 1 FROM spot_evidence_holds)
  OR EXISTS (SELECT 1 FROM operator_spot_holds)
BEGIN
  SELECT RAISE(ABORT, 'promotion_multi_bootstraps: a promotion bundle bootstraps only an empty, freshly migrated database');
END;

DROP TRIGGER promotion_v4_empty_target;
CREATE TRIGGER promotion_v4_empty_target BEFORE INSERT ON promotion_v4_manifests
WHEN EXISTS (SELECT 1 FROM sources)
 OR EXISTS (SELECT 1 FROM source_releases)
 OR EXISTS (SELECT 1 FROM source_records)
 OR EXISTS (SELECT 1 FROM source_record_match_keys)
 OR EXISTS (SELECT 1 FROM source_observations)
 OR EXISTS (SELECT 1 FROM source_entities)
 OR EXISTS (SELECT 1 FROM source_record_entities)
 OR EXISTS (SELECT 1 FROM spots)
 OR EXISTS (SELECT 1 FROM spot_source_entities)
 OR EXISTS (SELECT 1 FROM spot_field_provenance)
 OR EXISTS (SELECT 1 FROM spot_field_attenuations)
 OR EXISTS (SELECT 1 FROM tile_snapshot_parts)
 OR EXISTS (SELECT 1 FROM tile_snapshots)
 OR EXISTS (SELECT 1 FROM tile_snapshot_spots)
 OR EXISTS (SELECT 1 FROM review_items)
 OR EXISTS (SELECT 1 FROM review_decisions)
 OR EXISTS (SELECT 1 FROM review_removal_applications)
 OR EXISTS (SELECT 1 FROM review_removal_resolutions)
 OR EXISTS (SELECT 1 FROM review_match_applications)
 OR EXISTS (SELECT 1 FROM review_relocation_holds)
 OR EXISTS (SELECT 1 FROM review_relocation_applications)
 OR EXISTS (SELECT 1 FROM review_relocation_resolutions)
 OR EXISTS (SELECT 1 FROM reports)
 OR EXISTS (SELECT 1 FROM report_moderation)
 OR EXISTS (SELECT 1 FROM report_rate_windows)
 OR EXISTS (SELECT 1 FROM app_attest_keys)
 OR EXISTS (SELECT 1 FROM app_attest_challenges)
 OR EXISTS (SELECT 1 FROM promotion_bootstraps)
 OR EXISTS (SELECT 1 FROM promotion_bootstrap_completions)
 OR EXISTS (SELECT 1 FROM promotion_review_match_attestations)
 OR EXISTS (SELECT 1 FROM raw_artifacts)
 OR EXISTS (SELECT 1 FROM source_checks)
 OR EXISTS (SELECT 1 FROM source_refresh_candidates)
 OR EXISTS (SELECT 1 FROM promotion_multi_bootstraps)
 OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_sources)
 OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_completions)
 OR EXISTS (SELECT 1 FROM cross_source_candidates)
 OR EXISTS (SELECT 1 FROM cross_source_decisions)
 OR EXISTS (SELECT 1 FROM cross_source_merge_applications)
 OR EXISTS (SELECT 1 FROM promotion_cross_source_merge_attestations)
 OR EXISTS (SELECT 1 FROM community_reconciliation_applications)
 OR EXISTS (SELECT 1 FROM community_reconciliation_evidence)
 OR EXISTS (SELECT 1 FROM report_terms_versions)
 OR EXISTS (SELECT 1 FROM community_effect_applications)
 OR EXISTS (SELECT 1 FROM community_effect_evidence)
 OR EXISTS (SELECT 1 FROM community_publication_holds)
 OR EXISTS (SELECT 1 FROM promotion_multi_bootstrap_additive_releases)
 OR EXISTS (SELECT 1 FROM derived_coordinate_geocodes)
 OR EXISTS (SELECT 1 FROM derived_coordinate_reviews)
 OR EXISTS (SELECT 1 FROM community_evidence_upgrades)
 OR EXISTS (SELECT 1 FROM community_absence_applications)
 OR EXISTS (SELECT 1 FROM community_absence_evidence)
 OR EXISTS (SELECT 1 FROM community_absence_holds)
 OR EXISTS (SELECT 1 FROM community_artifact_ledger)
 OR EXISTS (SELECT 1 FROM community_evidence_reports)
 OR EXISTS (SELECT 1 FROM promotion_v4_manifests)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_chunks)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_tile_parts)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_tiles)
 OR EXISTS (SELECT 1 FROM promotion_v4_applied_chunks)
 OR EXISTS (SELECT 1 FROM promotion_v4_completions)
 OR EXISTS (SELECT 1 FROM promotion_v4_chunk_sessions)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_sources)
 OR EXISTS (SELECT 1 FROM promotion_v4_expected_releases)
  OR EXISTS (SELECT 1 FROM area_location_anchors)
  OR EXISTS (SELECT 1 FROM spot_location_anchors)
  OR EXISTS (SELECT 1 FROM area_precision_upgrades)
  OR EXISTS (SELECT 1 FROM area_anchor_relocation_deltas)
  OR EXISTS (SELECT 1 FROM spot_location_authorities)
  OR EXISTS (SELECT 1 FROM area_point_mappings)
  OR EXISTS (SELECT 1 FROM promotion_location_evidence_attestations)
  OR EXISTS (SELECT 1 FROM spot_evidence_holds)
  OR EXISTS (SELECT 1 FROM operator_spot_holds)
BEGIN SELECT RAISE(ABORT, 'v4 requires a fresh GREEN database'); END;
