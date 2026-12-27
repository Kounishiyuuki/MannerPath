// DATA_DB 0036 (ADR-0025): normal holds and lifts keep working; a personal-information hold and its one scrub work;
// after the scrub the row is frozen, its hold audit (who, when, history) included, and it is never deleted.
import { test } from "node:test";
import assert from "node:assert/strict";
import { migratedSqlite } from "./support/sqlite-d1.ts";

const H = "a".repeat(64), R = "b".repeat(64);
const HISTORY = '[{"operationId":"hold-old-0001","reason":"inaccurate","heldBy":"op","heldAt":"2026-12-01T00:00:00Z","liftedBy":"op","liftedAt":"2026-12-01T01:00:00Z","basis":"heldInError"}]';

function archived() {
  const db = migratedSqlite();
  db.prepare(`INSERT INTO community_publication_archive (application_id, artifact_sha256, artifact_json, release_content_sha256, spot_id, applied_at)
    VALUES ('ca_01ARZ3NDEKTSV4RRFFQ69G5FAV', ?, '{}', ?, 'sp_test0001', '2026-12-01T00:00:00Z')`).run(H, R);
  const run = (sql: string) => db.exec(`UPDATE community_publication_archive SET ${sql}`);
  return { db, run };
}
const hold = (id: string, reason: string) => `hold_operation_id='${id}', hold_reason='${reason}', held_by='op', held_at='2026-12-02T00:00:00Z'`;
const SCRUB = "artifact_json=NULL, scrubbed_at='2026-12-02T01:00:00Z', scrubbed_by='op'";
const FROZEN = /the archived decision is immutable/;

test("0036: a normal hold and lift still change only the hold columns, and the history only grows", () => {
  const { run } = archived();
  run(hold("hold-norm-0001", "inaccurate"));
  run(`hold_operation_id=NULL, hold_reason=NULL, held_by=NULL, held_at=NULL, hold_history_json='${HISTORY}'`);
  run(hold("hold-norm-0002", "other"));
  assert.throws(() => run("hold_history_json='[]'"), FROZEN, "history never shrinks");
});

test("0036: after a personal-information scrub, content, hold, hold audit and the row itself are frozen", () => {
  const { db, run } = archived();
  run(`${hold("hold-pii-0001", "personalInformation")}, hold_history_json='${HISTORY}'`);
  run(SCRUB);
  for (const [what, sql] of [
    ["restore the content", "artifact_json='{}', scrubbed_at=NULL, scrubbed_by=NULL"],
    ["lift the hold (republish)", "hold_operation_id=NULL, hold_reason=NULL, held_by=NULL, held_at=NULL"],
    ["replace the hold operation", "hold_operation_id='hold-pii-0002'"],
    ["change who held it", "held_by='someone-else'"],
    ["change when it was held", "held_at='2020-01-01T00:00:00Z'"],
    ["append to the hold history", `hold_history_json='${HISTORY.slice(0, -1)},{"operationId":"x"}]'`],
    ["rewrite the scrub audit", "scrubbed_by='someone-else'"],
  ] as const) {
    assert.throws(() => run(sql), FROZEN, what);
  }
  assert.throws(() => run("hold_reason='other'"), /CHECK constraint failed/, "the reason stays personalInformation");
  assert.throws(() => db.exec("DELETE FROM community_publication_archive"), /rows are never deleted/);
  const row = db.prepare("SELECT artifact_json, hold_operation_id, held_by, held_at, hold_history_json FROM community_publication_archive").get();
  assert.deepEqual({ ...row }, { artifact_json: null, hold_operation_id: "hold-pii-0001", held_by: "op", held_at: "2026-12-02T00:00:00Z", hold_history_json: HISTORY });
});

test("0036: a scrub needs an active personal-information hold", () => {
  const { run } = archived();
  assert.throws(() => run(SCRUB), /CHECK constraint failed/);
  run(hold("hold-other-0001", "other"));
  assert.throws(() => run(SCRUB), /CHECK constraint failed/);
});
