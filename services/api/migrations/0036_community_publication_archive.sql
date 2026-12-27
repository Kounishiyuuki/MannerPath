-- ADR-0025: what an ID-preserving rebuild needs to rebuild a published community (user-report) spot exactly. The rebuild
-- of production starts from a fresh database, and the 0020/0025 triggers apply a userReport release only through its
-- applied application, which needs the imported artifact. DATA_DB otherwise keeps only the artifact's digest, so this
-- table keeps the sanitized artifact itself. The artifact is the operator's review decision. It is not the report: it
-- has no note, host name, hours note, submitter key, device data or observation date (src/reports/evidence-artifact.ts).
--
-- One row per applied new-spot application. Each row carries:
-- - the artifact bytes and their SHA-256, re-hashed on every rebuild;
-- - the canonical spot ID it resolved to, so the ID survives a rebuild;
-- - when it was applied, which the rebuild re-applies at (evidence is usable only before its day);
-- - the active operator hold, if any (ADR-0024).
--
-- The row carries the hold because a held spot is in no tile, so no bundle carries its spots row. Without this row a
-- rebuild would publish the spot again under a new ID.
--
-- The row travels in the promotion bundle with the community releases. No column references spots: a held spot's
-- row exists only here.

CREATE TABLE community_publication_archive (
  application_id          TEXT PRIMARY KEY CHECK (length(application_id) = 29 AND application_id GLOB 'ca_[0-9A-HJKMNP-TV-Z]*'),
  artifact_sha256         TEXT NOT NULL UNIQUE CHECK (length(artifact_sha256) = 64 AND artifact_sha256 NOT GLOB '*[^0-9a-f]*'),
  -- NULL once scrubbed: a spot held for personal information keeps no listing content anywhere (ADR-0025 §PII).
  artifact_json           TEXT CHECK (artifact_json IS NULL OR (json_valid(artifact_json) AND length(artifact_json) <= 65536)),
  release_content_sha256  TEXT NOT NULL UNIQUE CHECK (length(release_content_sha256) = 64 AND release_content_sha256 NOT GLOB '*[^0-9a-f]*'),
  spot_id                 TEXT NOT NULL UNIQUE CHECK (length(spot_id) BETWEEN 8 AND 64),
  applied_at              TEXT NOT NULL CHECK (applied_at GLOB '[0-9][0-9][0-9][0-9]-[0-1][0-9]-[0-3][0-9]T[0-2][0-9]:[0-5][0-9]:[0-5][0-9]Z'),
  hold_operation_id       TEXT CHECK (hold_operation_id IS NULL OR length(hold_operation_id) BETWEEN 8 AND 64),
  hold_reason             TEXT CHECK (hold_reason IS NULL OR hold_reason IN ('inaccurate', 'rightsInfringement', 'personalInformation', 'other')),
  held_by                 TEXT CHECK (held_by IS NULL OR length(held_by) BETWEEN 1 AND 64),
  held_at                 TEXT,
  -- Every lifted hold, oldest first, so a rebuild re-records it and a retried operation ID is never reused (ADR-0024).
  hold_history_json       TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(hold_history_json) AND json_type(hold_history_json) = 'array'),
  scrubbed_at             TEXT,
  scrubbed_by             TEXT CHECK (scrubbed_by IS NULL OR length(scrubbed_by) BETWEEN 1 AND 64),
  -- Scrubbed exactly when the content is gone, and only under an active personal-information hold, which then stays.
  CHECK ((scrubbed_at IS NULL) = (scrubbed_by IS NULL) AND (scrubbed_at IS NULL) = (artifact_json IS NOT NULL)),
  CHECK (scrubbed_at IS NULL OR hold_reason IS 'personalInformation'),
  CHECK ((hold_operation_id IS NULL) = (hold_reason IS NULL) AND (hold_reason IS NULL) = (held_by IS NULL)
         AND (held_by IS NULL) = (held_at IS NULL))
);

-- The archived decision never changes. Only the hold columns may change, and only through a hold or a lift; the
-- history only grows. The one exception is the scrub: the content goes, once, under a personal-information hold,
-- and from then on the row, its hold and its hold audit (who, when, history) are frozen (no lift can republish what is
-- no longer there). The digests stay,
-- so the audit still proves which reviewed artifact the spot came from.
CREATE TRIGGER community_publication_archive_immutable
BEFORE UPDATE ON community_publication_archive
WHEN NEW.application_id IS NOT OLD.application_id OR NEW.artifact_sha256 IS NOT OLD.artifact_sha256
  OR (NEW.artifact_json IS NOT OLD.artifact_json AND NOT (OLD.scrubbed_at IS NULL AND NEW.scrubbed_at IS NOT NULL AND NEW.artifact_json IS NULL))
  OR (OLD.scrubbed_at IS NOT NULL AND (NEW.scrubbed_at IS NOT OLD.scrubbed_at OR NEW.scrubbed_by IS NOT OLD.scrubbed_by
      OR NEW.hold_operation_id IS NOT OLD.hold_operation_id OR NEW.held_by IS NOT OLD.held_by OR NEW.held_at IS NOT OLD.held_at
      OR NEW.hold_history_json IS NOT OLD.hold_history_json))
  OR NEW.release_content_sha256 IS NOT OLD.release_content_sha256
  OR NEW.spot_id IS NOT OLD.spot_id OR NEW.applied_at IS NOT OLD.applied_at
  OR json_array_length(NEW.hold_history_json) < json_array_length(OLD.hold_history_json)
  OR substr(NEW.hold_history_json, 1, length(OLD.hold_history_json) - 1) IS NOT substr(OLD.hold_history_json, 1, length(OLD.hold_history_json) - 1)
BEGIN
  SELECT RAISE(ABORT, 'community_publication_archive: the archived decision is immutable; only the hold columns change');
END;

CREATE TRIGGER community_publication_archive_no_delete
BEFORE DELETE ON community_publication_archive
BEGIN
  SELECT RAISE(ABORT, 'community_publication_archive: rows are never deleted; hold the spot instead');
END;

-- The three bootstrap guards name every table: a target holding an archive row is not empty.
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
  OR EXISTS (SELECT 1 FROM community_publication_archive)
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
  OR EXISTS (SELECT 1 FROM community_publication_archive)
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
  OR EXISTS (SELECT 1 FROM community_publication_archive)
BEGIN SELECT RAISE(ABORT, 'v4 requires a fresh GREEN database'); END;
