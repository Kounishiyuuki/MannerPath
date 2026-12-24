# v1.1 (9) リリース手順書 — テキスト申請（2026-12-24）

準備と手順だけ。規約の正式承認・公開、本番 migration、Secret、受付開始、ASC、審査提出、有料契約はどれも行っていない。
各段階は運営者の承認後に実行する。判断材料は [`V1_1_LAUNCH_PREP.md`](V1_1_LAUNCH_PREP.md)、本番の段階検査は
[`V1_PRODUCTION_INTAKE.md`](V1_PRODUCTION_INTAKE.md) §4〜§5。

## 0. 現在の状態（2026-12-24）

| 項目 | 状態 |
| --- | --- |
| main | `05192f3`（#495・#494 マージ済み）。CI（PR validation・Pages artifact validation）成功 |
| Production source health | 12-17 以降毎日 failure。本番に載っている 6 ソースのうち、Minato は 403（取得元が GitHub の実行環境を拒否）、Osaka は接続タイムアウトで、どちらも取得の失敗でありデータの変化ではない。Toshima・Takamatsu の `pageFactScopeMissing` と Kochi・Yonago は本番に載っていない。health は助言のみで、データを変えない。**リリースを妨げない**（§5） |
| migration 承認記録 | 14 件すべての SHA-256 が現在のファイルと一致 |
| 本番 DB | 2026-12-24 に `SELECT name FROM d1_migrations` だけで確認：DB（`9908396f…`、GREEN）は 0001〜0033 の 33 件、REPORTS_DB（`e641b1df…`）は 0001〜0003 の 3 件が適用済み。未適用は期待値（DB 0034〜0035、REPORTS_DB 0004〜0012）と一致。ID は `wrangler.jsonc` と 2026-12-20 の切り替え記録によるもので、管理画面の binding との照合は未実施 |

## 1. 規約の正式承認（運営者）

### 1.1 承認で決めること

1. 規約本文（`docs/legal/REPORT_TERMS_CANDIDATE.md`）の承認。D1〜D12 は決定済み（`V1_1_LAUNCH_PREP.md` §1）
2. 版：`report-terms.<正式承認日 YYYY-MM-DD>`
3. 施行日：受付開始日（§3 の手順 6 の予定日）
4. 承認者名（GitHub のハンドル）と承認日

### 1.2 承認版の作り方（候補からの変更はこれだけ）

予行演習（版 `report-terms.2026-12-31`・施行日 `2027-01-15` の仮の値）で、次の変更だけで `scripts/prepare-report-terms.py` が
`prepared-not-approved`（未解決の記述なし）になることを確認した。

1. 見出し直下の `>` で始まる注記（CANDIDATE の説明）を削除
2. 「版」と「施行日」の `〔MAINTAINER-INPUT …〕` を実際の値にする
3. 「英語の参考訳は…準備方針です。本文の正式承認は未了です。」を「日本語を正文とします。英語の参考訳を別に公開する場合も、日本語の本文が優先します。」にする
4. 第11条の規約 URL の「（予定URL・未公開。…）」を削除

### 1.3 承認を反映する PR（1 本。`docs/COMMUNITY_LAUNCH_CHECKLIST.md` B）

| ファイル | 変更 |
| --- | --- |
| `docs/legal/report-terms/<版>.md` | §1.2 の承認版 |
| `services/api/src/reports/community-publication.ts` | `COMMUNITY_PUBLICATION` を `approved`（版・パス・SHA-256・規約 URL・承認者・日付） |
| `apps/apple/.../Features/Reports/Terms/<版>.md` | 承認版とバイト単位で同一 |
| `apps/apple/.../Features/Reports/ReportDomain.swift` | `ReportTerms.documents` に版を追加（`isDraft: false`）。草案版は過去の下書き用に残す |
| `docs/SOURCES.md` | 利用者報告の出典を approved に。ライセンス・出典表示・承認者と日付 |
| `site/terms/reports/index.html`（新規） | 承認版の規約ページ（URL：`https://kounishiyuuki.github.io/MannerPath/terms/reports/`） |
| `site/privacy/index.html` | §5 を `V1_1_LAUNCH_PREP.md` §3 の差し替え案に |

- サーバーの `termsVersion`（`/v1/config`）は `CURRENT_REPORT_TERMS` から自動で承認版になる。利用者報告の出典の
  `licenseUrl` は `termsUrl` から自動で規約ページになる。
- 検証：`npm run community:status` が `problems: []`、`test/community-activation.test.ts`、`make contract`、`make api-validate`、`make apple-validate`。
- **`site/` は main へのマージで自動公開される**。このため、この PR のマージが規約ページとプライバシーポリシーの公開になる。
  方針（2026-12-24）：**TestFlight 用のビルドを作る前に公開する**。施行日は受付開始の予定日を書く（§6 の 2）。

## 2. TestFlight

### 2.1 確認済みの設定（main、`xcodebuild -showBuildSettings -configuration Release`）

| 項目 | 値 |
| --- | --- |
| バージョン | 全ターゲット `MARKETING_VERSION = 1.1`、`CURRENT_PROJECT_VERSION = 9`（iPhone・Watch・Widget・Watch Widget） |
| 申請機能 | iPhone の Release に `MANNERPATH_REPORTS_ENABLED = YES` |
| 署名 | Team `58A7G4U27M`、App Group `group.com.kounishiyuuki.MannerPath`（4 ターゲット共通） |
| App Attest | ソースの entitlement は `development`。App Store／TestFlight 向けに書き出すと `production` になる（2026-10-13 の書き出しで確認済み、`APPLE_DISTRIBUTION_READINESS.md`）。書き出し後に `make apple-beta-preflight` で確認する |
| 許可ビルド番号 | サーバーの `bundleVersions: "9"` と一致（`production-v1-check` が検査） |
| iPhone・Watch・Widget への影響 | 最後に `make apple-validate`（iOS 337・watchOS 37 成功）を実行した後、`apps/` に変更なし |

### 2.2 アーカイブとアップロード（§1.3 の PR のマージ後）

承認版の規約をアプリに同梱する必要があるため、**アーカイブは §1.3 の PR のマージ後**に行う。

1. main を最新にして `make apple-validate`
2. Xcode で MannerPath スキームを Release でアーカイブ → App Store Connect 向けに書き出し
3. `make apple-beta-preflight`（書き出した `.app` を指定）で `appattest-environment = production` などを確認
4. TestFlight にアップロード（運営者の承認後）

### 2.3 #492 実機確認（最小）

1. 署名済み 1.1 (9) を TestFlight から入れる。閲覧・Watch・Widget が v1.0 と同じに動く
2. §3 の手順 5 の後、受付を開ける前は申請の入口が「利用できません」の表示になる
3. §3 の手順 6 の後：場所を追加 → 規約（承認版）に同意 → 送信。写真の入力がない
4. 管理ツールで修正・独立確認・承認 → `publish-accepted` → promotion → 地図に表示（§3.2 の注意）

## 3. 本番作業の実行順序（すべて運営者の承認後）

`services/api` で実行する。各段階の後に `npm run production:v1-check -- --stage <段階>` が PASS の場合だけ次へ進む。

| 手順 | 作業 | 検査 |
| --- | --- | --- |
| 1 | 未適用の migration を**読み取りだけ**で確認する：`PRODUCTION_ADMIN_GATE_PROCEDURE.md` の `SELECT name, applied_at FROM d1_migrations` を両 DB に（`wrangler d1 migrations list` はレジャー表を作ることがあるので使わない）。期待値は REPORTS_DB 0004〜0012、DB 0034〜0035。違えば止める | — |
| 2 | `npm run production:v1-plan` で設定を生成して読む（R2 なし、registration paused、Cron `2-57/5 * * * *`、`REPORT_RETENTION=cleanup`）。`npm ci` の後に行う | — |
| 3 | 両 DB の D1 Time Travel の位置を控える | `before-db` |
| 4 | migration 適用：REPORTS_DB 0004〜0012、DB 0034〜0035 | `after-db` |
| 5 | Secret（対話で入力）：`REPORT_SUBMITTER_PEPPER`、`RATE_LIMIT_KEY_PEPPER`。生成設定でデプロイ（Cron を含む）。受付はまだ閉じている | `after-deploy` |
| 6 | 受付開始：`REPORT_APP_ATTEST_APP_ID` を設定し、`REPORT_REGISTRATION=enabled` でデプロイ | `after-intake` |
| 7 | 利用者報告の公開：ローカルで `npm run community:activate -- --terms-version <版>` → `local:pipeline` → promotion（`ID_PRESERVING_PROMOTION_RUNBOOK.md`） | promotion の検査 |

### 3.1 受付開始前の安全な実機 E2E

- 手順 6 の後でも、申請できるのは **1.1 (9) の署名済みアプリだけ**：App Attest は `bundleVersions: "9"` だけを受け付け、
  v1.0 (8) は申請機能がビルドで無効。1.1 の公開前は TestFlight のテスターだけが申請できる。
- そのため、手順 6 の直後に TestFlight で #492 を行えば、一般の利用者に影響させずに本番で通しの確認ができる。
- 確認に使う申請は、**実在を独立して確認できる場所**にする（承認すると promotion で v1.0 の利用者にも表示されるため）。
  公開まで確かめない場合は、承認後に `publish-accepted` を実行せずに止めるか、却下する。

#### 3.1.1 実行記録（2026-12-25、本番、読み取り専用の照会）

- 受付開始：施行日後の 2026-12-25 01:17 JST、Worker version `70deb5c5`、`production:v1-check --stage after-intake` failed 0。
- 運営者が TestFlight 1.1 (9) から**送信テスト**を 1 件送信（掲載目的ではない任意の位置・内容。**掲載しない**。却下操作の検証に使う）。
- App Attest：`app_attest_keys` 1 行（environment `production`、sign_count 1、登録 2026-12-24T17:55:14Z）、失効 0。
  申請の `attestation_status` は `verified`。新規鍵の登録と認証の両方を本番で確認（after-intake の UNVERIFIED 項目を解消）。
- 保存：`reports` 1 行 `rp_4791NRBSY4D0A1RA6QEFV77B67`（`missing`、received 2026-12-24T17:55:15Z、minimize_after +90 日）、
  `report_moderation` は `pending` / `notQueued`。
- 規約同意：`accepted_terms_version` = `report-terms.2026-12-24`（承認版と一致）。
- 重複防止：`reports` 1、`report_idempotency` 1、鍵 1。二重登録なし。
- 入力内容：施設名なし、種類 `unknown`、他の項目も未入力。現在の画面と API はこれを受け付ける（v1.1 (10) で必須化を検討中）。
- 未実施：却下操作、正本 DB・promotion・地図（この申請は掲載しない）。

### 3.2 停止とロールバック

| 状況 | 操作 |
| --- | --- |
| 受付だけを止める | `npm run production:v1-stop`（App Attest App ID を削除。既存の鍵も止まる。閲覧は止まらない）→ `--stage stopped` |
| 公開した 1 か所に問題 | `reports:moderate -- spot-hold …` → promotion（ADR-0024） |
| 申請者からの削除依頼 | `reports:moderate -- redact-report <id> <id>`（本番の REPORTS_DB に対して、通常の remote 指定で） |
| Worker を戻す | `production-v1-plan` が出力するロールバック手順の順で：全受付停止 → 保持処理 off → Cron 削除（反映に最大 15 分）→ 指定バージョンへ |
| スキーマを戻す | 旧 Worker は新しい表と列を参照しないため不要。必要なら手順 3 の Time Travel の位置へ（受付開始前に限る。Free は 7 日以内） |
| 無料枠の上限 | 超過は課金されず失敗するだけ。停止基準（`V1_PRODUCTION_INTAKE.md` §3）に当たれば受付を止める |

## 4. 審査提出のタイミング（運営者の判断）

審査時に受付が閉じていると、審査担当者には申請の入口が「利用できません」と表示される。推奨は、**手順 6（受付開始）と
#492 の確認の後に審査へ提出**すること（施行日 = 受付開始日）。1.1 の公開前の受付は TestFlight のテスターと審査担当者に限られる。

## 5. Production source health の内訳（2026-12-24 の実行、advisory）

| ソース | 本番 | 結果 | 意味 |
| --- | --- | --- | --- |
| minato-designated-smoking-areas | 公開中 | 403（accessBlocked） | 取得元が GitHub Actions からの取得を拒否。取得の失敗で、施設の閉鎖ではない。アクセス制限は回避しない |
| osaka-designated-smoking-areas | 公開中 | タイムアウト | 接続の失敗。同上 |
| toshima / takamatsu | 未公開 | 公式ページの該当記述が見つからない | 将来の公開前に公式ページを再確認する。今は影響なし |
| kochi / yonago | 未公開 | タイムアウト・リダイレクト | 影響なし |
| chuo ×2、shibuya、musashino | Chuo・Shibuya は未公開、Musashino は公開中 | 内容の変化・定期レビュー期限 | 要レビュー（advisory） |

Minato・Osaka は手元からの再取得で確認できる（運営者の任意作業）。どちらも v1.1 の申請機能とは独立している。

## 6. 一括承認票（運営者が一度で判断する項目）

| # | 項目 | 内容 |
| --- | --- | --- |
| 1 | 承認対象の規約全文 | `docs/legal/REPORT_TERMS_CANDIDATE.md`（main、148 行、最終変更 `9c96ffb`、SHA-256 `6759fddf825673ad0d8a2fd18147dc5b62186d426a7f422bb0f56bfb1b3acb85`）。英語の参考訳 `REPORT_TERMS_CANDIDATE_EN.md`（`0d7a7cd3…`）は正文ではない。承認版は §1.2 の 4 か所を変えたもので、その SHA-256 は版の値で変わるため、反映 PR で確定する |
| 2 | 版・施行日・承認者 | 版 `report-terms.<正式承認日>`。施行日 = 受付開始の**予定日**（§3 の手順 6）。予定日より受付が遅れる場合は、受付前に版を改めるか、施行日は受付開始以前でよいかを判断する。承認者 = GitHub `Kounishiyuuki` |
| 3 | 規約公開 PR | §1.3 の 7 ファイル。マージで規約ページとプライバシーポリシーが公開される |
| 4 | TestFlight | §2.2（公開 PR のマージ後にアーカイブ → `make apple-beta-preflight` → アップロード） |
| 5 | 本番 migration | REPORTS_DB 0004〜0012、DB 0034〜0035（§0 の SELECT で期待値と一致）。順序は §3 |
| 6 | Secret・デプロイ・Cron・受付開始 | §3 の手順 5〜6。Cron は `2-57/5 * * * *`（Workers Free） |
| 7 | 署名済み実機の E2E | §2.3 と §3.1。加えて：(a) 1.1 (9) で App Attest の登録と申請が通る（`after-intake` の検査と実機の送信）。(b) v1.0 (8) では申請の入口がない（ビルドで無効）。サーバーは許可リスト外のビルドを `bundleVersion` で拒否する（`test/app-attest-verify.test.ts`、`test/app-attest-api.test.ts`） |
| 8 | ASC と審査提出 | App Privacy・UGC・審査メモの回答は `V1_1_LAUNCH_PREP.md` §4。写真は収集しない。リリース方法は**承認後に自動公開**。提出は §4 のとおり受付開始と #492 の後 |
