-- ADR-0023: a new community spot may carry the name its operator reviewed (REPORTS_DB 0012 `display_name`). The name
-- arrives only inside the sealed review artifact and is stored on the imported application, from which the community
-- release (adapter v4) takes it. Bounds match the report store: 1–60 characters, no control characters, no `,` `"`.
-- Nullable: an application without a reviewed name resolves to an unnamed spot exactly as before.
ALTER TABLE community_reconciliation_applications ADD COLUMN display_name TEXT
  CHECK(display_name IS NULL OR (length(display_name) BETWEEN 1 AND 60 AND display_name NOT GLOB '*[,"]*'
    AND display_name NOT GLOB ('*[' || char(1) || '-' || char(31) || char(127) || ']*')));

-- The name is part of the imported decision: like the rest of the application it never changes after import.
CREATE TRIGGER community_reconciliation_applications_name_immutable
BEFORE UPDATE OF display_name ON community_reconciliation_applications
WHEN NEW.display_name IS NOT OLD.display_name
BEGIN
  SELECT RAISE(ABORT, 'community_reconciliation_applications: the reviewed name is part of the imported artifact');
END;
