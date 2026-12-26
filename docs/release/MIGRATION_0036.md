# DATA_DB migration 0036 — community_publication_archive（ADR-0025）

運営者が実施する本番作業の手順です。Claude は本番に適用していません。本番の状態は 2026-12-26 に読み取り（SELECT）だけで
確認しました。

## 1. 何が変わるか

ファイル：`services/api/migrations/0036_community_publication_archive.sql`
（SHA-256 `f7123317bf503d5fe62ac58c9729dbf12b4d527bff0791b63da1cd1e3d657d98`、311 行。全文はこのファイルです）

| 種類 | 名前 | 内容 |
| --- | --- | --- |
| 新しいテーブル | `community_publication_archive` | 承認済み申請 1 件につき 1 行。列は ADR-0025「Implementation」の表のとおり。`spots` への外部キーはない |
| 新しいトリガー | `community_publication_archive_immutable` | 決定内容（成果物・ID・反映日時）は変更不可。変えられるのは hold の列と、一度だけの scrub。履歴は増えるだけ |
| 新しいトリガー | `community_publication_archive_no_delete` | 行の削除を拒否 |
| 置き換えるトリガー | `promotion_bootstraps_empty_target`、`promotion_multi_bootstraps_empty_target`、`promotion_v4_empty_target` | 0035 の定義に `OR EXISTS (SELECT 1 FROM community_publication_archive)` を 1 行ずつ加えただけ（空の移行先かどうかの判定に新テーブルを含める） |

既存のテーブル・列・行は変更しません。

## 2. 既存データへの影響

- 2026-12-26 の読み取り結果：適用済みの最終は `0035_operator_spot_holds.sql`。`spots` 521 件、申請由来の release は 0 件、
  `community_artifact_ledger` は 0 件。
- したがって新テーブルは空のまま作られ、移すべき既存データはありません。
- 申請由来のスポットがすでにある DB に適用した場合は、promotion の export が「archive row がない」として停止します
  （fail closed）。今の本番はこれに当たりません。

## 3. 既存 Worker との互換性

- Worker のリクエスト処理（`src/app.ts`・`src/index.ts`）は新テーブルを参照しません。新テーブルを使うのは運営者の
  ローカルツール（`reports:publish`、`reports:moderate`）と promotion だけです。
- 置き換える 3 つのトリガーは promotion の bootstrap 挿入時にしか動きません。Worker の書き込み経路には関係しません。
- そのため、適用の前後で Worker の再デプロイは不要です。旧コードの Worker と新しいスキーマは共存できます。

## 4. Workers Free / D1 Free への影響

- 適用時：DDL 数文の書き込みだけです。
- 運用時：公開 1 件につき 1 行（成果物 JSON 約 2 KB）、hold・lift・scrub 1 回につき更新 1 回。D1 Free の容量 5 GB に
  対して無視できる量です。
- Worker の CPU：リクエスト経路が読まないため、変化しません。
- 有料サービスや新しいトークンは不要です。

## 5. 手順（運営者、本番データの昇格とは別のリリースで行う）

`cd services/api`、Node 24、運営者自身の Wrangler ログインで行います。

1. **対象 DB の確認。** 稼働中の本番 Worker の `DB` binding が指す DB を、`PRODUCTION_ADMIN_GATE_PROCEDURE.md` の読み取り
   手順で確認します。`wrangler.jsonc` の `env.production` の `DB` は `mannerpath-production-green-20261220` です。違う場合は
   止めます。
2. **適用前の確認（読み取り）：**
   `npx wrangler d1 execute mannerpath-production-green-20261220 --remote --json --command "SELECT name FROM d1_migrations ORDER BY id DESC LIMIT 1"`
   期待値は `0035_operator_spot_holds.sql`。`wrangler d1 migrations list` は管理表を作ることがあるため使いません。
3. **バックアップ（Time Travel の位置を控える）：**
   `npx wrangler d1 time-travel info mannerpath-production-green-20261220 --json`。出力の bookmark を作業記録に残します
   （公開リポジトリには書かない）。
4. **適用：** `npx wrangler d1 migrations apply DB --env production --remote`。
   未適用は 0036 だけのはずです。表示される一覧が 0036 だけでなければ中止します。
5. **適用後の確認（読み取り）：**
   - `... --command "SELECT name FROM d1_migrations ORDER BY id DESC LIMIT 1"` → `0036_community_publication_archive.sql`
   - `... --command "SELECT count(*) AS n FROM community_publication_archive"` → `0`
   - `... --command "SELECT count(*) AS n FROM sqlite_master WHERE type='trigger' AND sql LIKE '%EXISTS (SELECT 1 FROM community_publication_archive)%'"` → `3`
   - `... --command "SELECT count(*) AS n FROM spots"` → 適用前と同じ（2026-12-26 は 521）
   - 公開 API の確認は `PRODUCTION_ADMIN_GATE_PROCEDURE.md` の手順で行い、地図タイルが変わっていないことを見ます。

## 6. 戻し方

- **最初の申請公開の前（表が空のとき）：**
  `npx wrangler d1 execute mannerpath-production-green-20261220 --remote --file migrations-rollback/0036_community_publication_archive.sql`
  - 新テーブルとそのトリガーを消し、3 つのガードを 0035 の定義に戻します。
  - 表に 1 行でもあると、最初の文で失敗して止まります。
  - `d1_migrations` の 0036 は残るため、再導入は新しい migration で行います。
  - ローカルでの確認：`test/migration-0036-rollback.test.ts`（0035 のスキーマと完全に一致すること、行があれば拒否すること）。
- **Time Travel：** 手順 3 の bookmark へ `npx wrangler d1 time-travel restore <DB> --bookmark=<bookmark>` で戻せます。
  ただし、その後の書き込みもすべて消えます。表が空のうちは、上の rollback ファイルを優先します。
- 表に行ができた後は戻しません（公開済みの申請地点を再構築する唯一の情報のため）。

## 7. この後の順序

1. 0036 を適用する（このページ）。
2. 適用後に本番 DATA_DB の snapshot を取り直す（`ID_PRESERVING_PROMOTION_RUNBOOK.md`）。
3. `reports:publish` の dry-run と apply（`ONE_COMMAND_PUBLISH.md`）。
4. GREEN の import と切り替え（runbook）。

確認用のテスト申請は公開しません（管理画面で却下する）。
