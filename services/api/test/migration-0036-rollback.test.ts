// DATA_DB 0036 (ADR-0025): the rollback file returns the schema to exactly what 0001-0035 build, and refuses while
// any archive row exists. docs/release/MIGRATION_0036.md.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { applyMigration, migrationFiles } from "./support/sqlite-d1.ts";

const sql = (f: string) => readFileSync(new URL(`../migrations/${f}`, import.meta.url), "utf8");
const ROLLBACK = readFileSync(new URL("../migrations-rollback/0036_community_publication_archive.sql", import.meta.url), "utf8");
function migrated(upTo: string): DatabaseSync {
  const db = new DatabaseSync(":memory:");
  db.exec("PRAGMA foreign_keys=ON;");
  for (const f of migrationFiles()) if (f <= upTo) applyMigration(db, sql(f));
  return db;
}
const schema = (db: DatabaseSync) => db.prepare("SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name").all()
  .map((r) => ({ ...r }));

test("0036 is the last migration, and its rollback restores the 0035 schema exactly", () => {
  assert.equal(migrationFiles().at(-1), "0036_community_publication_archive.sql");
  const before = migrated("0035_operator_spot_holds.sql");
  const after = migrated("0036_community_publication_archive.sql");
  assert.notDeepEqual(schema(after), schema(before));
  applyMigration(after, ROLLBACK);
  assert.deepEqual(schema(after), schema(before));
});

test("the 0036 rollback refuses, changing nothing, while an archive row exists", () => {
  const db = migrated("0036_community_publication_archive.sql");
  db.exec("PRAGMA ignore_check_constraints = ON;");
  db.prepare("INSERT INTO community_publication_archive (application_id, artifact_sha256, artifact_json, release_content_sha256, spot_id, applied_at) VALUES ('a','b','{}','c','sp_x0000000','2026-12-26T00:00:00Z')").run();
  db.exec("PRAGMA ignore_check_constraints = OFF;");
  const before = schema(db);
  assert.throws(() => applyMigration(db, ROLLBACK), /malformed JSON/);
  assert.deepEqual(schema(db), before);
  assert.equal((db.prepare("SELECT count(*) AS n FROM community_publication_archive").get() as { n: number }).n, 1);
});
