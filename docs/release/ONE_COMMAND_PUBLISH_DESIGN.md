# 承認済み申請の掲載を 1 コマンドにまとめる設計案（検討・未実装）

状態：**検討案**。コードは未変更。v1.1 (10) の作業とは別の PR で実装する。

## 1. 現状（承認から地図表示まで）

| # | 誰が | どこで | 操作 |
| --- | --- | --- | --- |
| 1 | 運営者 | Admin（`npm run reports:admin -- --remote --env production …`） | 一覧・詳細 → 独立確認の記録 → 修正 → 承認（2段階確認） |
| 2 | 運営者 | CLI | `community:activate`（初回のみ） |
| 3 | 運営者 | CLI（本番 REPORTS_DB + ローカル正本 DB） | `reports:moderate -- publish-accepted <operator>`（queue → propose → export → import → apply） |
| 4 | 運営者 | wrangler | 本番 DB の特定（読み取り）→ `d1 export`（書き込み権限・承認が必要） → `sqlite3` でローカル化 |
| 5 | 運営者/Claude | CLI | `promotion:id-preserving` → `v4:build` → `v4:verify` → `v4:apply-local` → `v4:prepare-import` → `v4:verify-import-plan` |
| 6 | 運営者 | wrangler | 本番への適用（手順書 `ID_PRESERVING_PROMOTION_RUNBOOK.md`） |
| 7 | Claude | 読み取り | タイル・`/v1/spots`・出典の確認、監査（`release:data-audit` 相当） |

Admin で完結するのは 1 だけ。2〜7 は毎回 10 前後のコマンドと、digest などの値の手入力が必要。

## 2. 提案：`npm run reports:publish -- --env production`

ローカルで動く 1 つのコマンドが 2〜7 を順に実行する。新しいサービス・常駐プロセス・有料機能は使わない（Workers Free のまま）。

1. **事前確認（読み取りだけ）**：本番 Worker の DB/REPORTS_DB の割り当て、migration の SHA-256、規約の版、
   `community:status`。どれかが期待と違えば何も書かずに停止する（`production:v1-check` の判定を再利用）。
2. **対象の表示**：承認済みで未反映の申請・正本 DB に入る地点（名称・種類・位置・独立確認の根拠）を一覧で表示する。
3. **確認は 1 回だけ**：`mannerpath-production` を打ち込ませる（既存の `--confirm-production` と同じ方式）。
   対話式の端末でだけ動き、CI・エージェントからは拒否する（`reports:moderate` の既存の制限をそのまま使う）。
4. **反映と promotion**：表の 3〜6 を順に実行する。digest は前の段階の出力をそのまま次へ渡し、手入力をなくす。
   各段階の後で既存の検証を必ず通し、失敗したらそこで止める。再実行すると、終わった段階は飛ばして続きから再開する
   （既存の `publish-accepted` と promotion は二重適用しない作りなので、それに合わせる）。
5. **公開結果の確認**：対象の地点が本番のタイルと `/v1/spots/{id}` に出ること、出典が
   「MannerPath 利用者報告（審査済み）」であること、ほかの地点数が変わらないことを GET だけで確認する。
6. **監査記録**：実行者・時刻・対象の申請 ID・地点 ID・各段階の digest・Time Travel の位置を、
   リポジトリ外の JSON に書く。個人データ（メモ・申請者の識別子・入力された名称）は書かない。

## 3. 変えないもの

- 承認の条件（独立確認の記録・2段階確認・CAS）、規約の版の確認、出典の承認、promotion の検証、REPORTS_DB を
  エクスポートしないこと、export の前の承認。
- 個別の非公開（`spot-hold`）と再公開（`spot-lift`）も、同じ仕組みの `--hold` / `--lift` として後から追加できる。

## 4. 未解決

- 本番 DB の export には D1 の書き込み権限が要る（Cloudflare の仕様）。毎回の運営者の承認を、
  手順 3 の 1 回の確認で兼ねてよいかは運営者が決める。
- Admin の画面に「掲載待ち N 件」を表示するのは読み取りだけで実装できる。掲載ボタンを画面に置くかは、
  本番への書き込みをブラウザーから行うことになるため別途判断する。
