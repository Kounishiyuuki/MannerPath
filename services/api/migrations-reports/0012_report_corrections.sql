-- Operator corrections of a report before it is accepted (ADR-0023). The reporter's original stays in `reports`
-- unchanged; each correction is an append-only row holding the COMPLETE reviewed values (a snapshot, not a delta), so
-- the newest row is what the review adopts and the history is every row in order.
--
-- `display_name` is a name the operator wrote or confirmed (for example from the reporter's host name after checking
-- it against the official source or the site). It is the only text that may later be published, and it is bounded:
-- 1–60 characters, no control characters and none of the CSV-breaking characters `,` `"`, so it travels unchanged in
-- the community release (src/pipeline/community-adapter.ts v4).
--
-- Corrections are allowed only while the report is open for review (pending/needsInfo, not queued, not minimized), so
-- an exported artifact is never changed by a later correction. Minimization (90 days, ADR-0007 §4) clears the values
-- and keeps only who corrected when: the same columns-to-NULL redaction as `reports`, never a delete.
CREATE TABLE report_corrections (
 operation_id TEXT PRIMARY KEY,
 report_id TEXT NOT NULL REFERENCES reports(report_id) ON DELETE CASCADE,
 display_name TEXT CHECK(display_name IS NULL OR (length(display_name) BETWEEN 1 AND 60
   AND display_name NOT GLOB '*[,"]*' AND display_name NOT GLOB ('*[' || char(1) || '-' || char(31) || char(127) || ']*'))),
 latitude REAL CHECK(latitude IS NULL OR latitude BETWEEN -90 AND 90),
 longitude REAL CHECK(longitude IS NULL OR longitude BETWEEN -180 AND 180),
 claim_spot_type TEXT, claim_spot_subtype TEXT, claim_access_type TEXT, claim_access_detail TEXT, claim_host_type TEXT,
 claim_environment TEXT, claim_supports_paper TEXT, claim_supports_heated TEXT,
 corrected_by TEXT NOT NULL CHECK(length(corrected_by) BETWEEN 1 AND 64 AND corrected_by NOT GLOB '*[^a-zA-Z0-9._-]*'),
 corrected_at TEXT NOT NULL,
 request_hash TEXT NOT NULL CHECK(length(request_hash)=64),
 cleared_at TEXT,
 CHECK((latitude IS NULL) = (longitude IS NULL)),
 CHECK(cleared_at IS NULL OR (display_name IS NULL AND latitude IS NULL AND claim_spot_type IS NULL AND claim_access_type IS NULL
   AND claim_environment IS NULL AND claim_supports_paper IS NULL AND claim_supports_heated IS NULL AND claim_host_type IS NULL
   AND claim_spot_subtype IS NULL AND claim_access_detail IS NULL))
);
CREATE INDEX report_corrections_report ON report_corrections(report_id,corrected_at,operation_id);

CREATE TRIGGER report_corrections_premise BEFORE INSERT ON report_corrections
WHEN NEW.cleared_at IS NOT NULL OR NOT EXISTS (SELECT 1 FROM reports r JOIN report_moderation m ON m.report_id=r.report_id
  WHERE r.report_id=NEW.report_id AND r.redacted_at IS NULL AND julianday(r.minimize_after) > julianday(NEW.corrected_at)
    AND m.reconciliation_state='notQueued' AND m.state IN ('pending','needsInfo'))
BEGIN
 SELECT RAISE(ABORT,'report_corrections: report is not open for review');
END;
CREATE TRIGGER report_corrections_no_replace BEFORE INSERT ON report_corrections
WHEN EXISTS(SELECT 1 FROM report_corrections WHERE operation_id=NEW.operation_id) BEGIN
 SELECT RAISE(ABORT,'report_corrections: immutable');
END;
-- The only permitted update is minimization: every value to NULL, cleared_at set once, identity columns unchanged.
CREATE TRIGGER report_corrections_only_clear BEFORE UPDATE ON report_corrections
WHEN OLD.cleared_at IS NOT NULL OR NEW.cleared_at IS NULL OR NEW.operation_id IS NOT OLD.operation_id OR NEW.report_id IS NOT OLD.report_id
  OR NEW.corrected_by IS NOT OLD.corrected_by OR NEW.corrected_at IS NOT OLD.corrected_at OR NEW.request_hash IS NOT OLD.request_hash
BEGIN
 SELECT RAISE(ABORT,'report_corrections: only minimization may change a correction');
END;
CREATE TRIGGER report_corrections_minimize AFTER UPDATE OF redacted_at ON reports
WHEN NEW.redacted_at IS NOT NULL AND OLD.redacted_at IS NULL BEGIN
 UPDATE report_corrections SET display_name=NULL,latitude=NULL,longitude=NULL,claim_spot_type=NULL,claim_spot_subtype=NULL,
   claim_access_type=NULL,claim_access_detail=NULL,claim_host_type=NULL,claim_environment=NULL,claim_supports_paper=NULL,
   claim_supports_heated=NULL,cleared_at=NEW.redacted_at
 WHERE report_id=NEW.report_id AND cleared_at IS NULL;
END;
