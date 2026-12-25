# v1.1 (9) 正式公開の準備 — テキスト申請のみ（2026-12-24）

準備と判断材料だけ。規約の正式承認・公開、本番 migration の適用、Secret の設定、受付開始、有料契約、ASC の変更・審査提出は
行っていない。写真付き申請は延期（`REPORT_ACTIVATION_PLAN.md` §5）。

## 1. D1〜D12 の最終判断案

運営者方針（2026-12-24）を規約候補（`docs/legal/REPORT_TERMS_CANDIDATE.md`）に反映した。**規約全文の確認後に正式承認**。

| ID | 最終判断案 | 規約・実装への反映 |
| --- | --- | --- |
| D1 | 公開するのは運営者が確認した事実と、運営者が確認して定めた施設名だけ | 第4条1・3、第5条。管理画面は申請者の名称を初期値にしない（ADR-0023） |
| D2 | MannerPath 独自のデータの大量取得・データベースとしての再配布・商用利用は事前許諾制。通常の閲覧・個別の参照・法令で認められる利用、事実そのもの、オープンデータの各ライセンスによる利用は制限しない | 第4条2を変更、第12条を新設。§2 の影響確認 |
| D3 | 出典「MannerPath 利用者報告（審査済み）」 | 変更なし（実装済み） |
| D4 | 受信後90日で最小化。5分ごとの少量処理（UTC `2-57/5 * * * *`） | 第6条（変更なし）。`production-v1-plan` の生成設定どおり |
| D5 | 既存の問い合わせ窓口（mannerpath.support@gmail.com）で個別対応 | 第8条・第11条（変更なし） |
| D6 | **旧案 A（申請情報だけ最小化）を採用**。独立して確認した場所の事実は公開を続けることがある。誤り・権利侵害・個人情報は調査のうえ訂正・非公開に向けて対応。**B（根拠から外して再審査）と C（全面取り下げ）は採用しない** | 第8条に明記。実行可能な処理との対応は §1.1 |
| D7 | テキスト申請だけを前提に App Privacy を回答（§4） | 写真は回答に含めない |
| D8 | 運営者名「MannerPath 運営」、窓口は既存のサポートメール | 版・施行日だけ承認時に記入 |
| D9 | 日本法、現行の免責、Apple 標準 EULA | 第10条・第11条（変更なし） |
| D10 | 1名で運営。新規地点は独立確認の記録が必須（実装済みの制約） | 変更なし |
| D11 | Workers Free で運用（決定済み） | §5 |
| D12 | 実際の申請機能に合わせて年齢区分・App Privacy を再回答（§4） | ASC で入力（承認後） |

### 1.1 第8条と、運営者が実際に実行できる処理

| 規約の記述 | 実行できる処理 | 状態 |
| --- | --- | --- |
| 審査中の申請を採用しない | `reports:moderate -- decide <reportId> rejected <運営者>`、管理ツールの「却下」 | 実行可能 |
| 申請情報と修正内容を90日を基準に最小化（第6条） | 5分ごとの保持処理（`REPORT_RETENTION=cleanup`）。修正履歴の値も同時に消える（0012） | 実行可能（本番では Cron 設定後） |
| 必要な場合は期限前に個別の申請を同じ方法で最小化 | `reports:moderate -- redact-report <reportId> <reportId>`（PR #495、ADR-0024。保持処理と同じ文を 1 件に実行。修正内容も消える） | PR #495 のマージ後に実行可能。完全消去（ADR-0021）は未実装で、規約も約束しない |
| 公開前の場所を取り下げる | `reports:moderate -- withdraw ca_…`（適用前の申請のみ）、`review-withdraw <reviewId>` | 実行可能 |
| 公開中の場所を個別に非公開にし、必要なら訂正のうえ再公開 | `reports:moderate -- spot-hold <spotId> <理由> <運営者> <operationId> <spotId>` → promotion。再公開は `spot-lift`（PR #495、DATA_DB 0035）。理由・対象・実行者・日時を記録。他の場所と公式データは変わらない | PR #495 のマージと 0035 の本番適用後に実行可能 |
| 第三者へ配布済みのデータの回収は保証しない | — | 記述どおり |

## 2. D2 の影響確認

| 対象 | 影響 | 変更 |
| --- | --- | --- |
| 自治体などのオープンデータ（CC BY 4.0 など） | 各ライセンスのまま。第12条3で制限しないと明記 | なし |
| 利用者報告の出典（community source） | `licenseName` は「MannerPath 利用者報告規約 (版)」、`licenseUrl` は規約 URL（`community-publication.ts`）。条件は規約第12条で示される | なし |
| API・地図タイル | 技術的な取得制限は追加しない（過剰なゲートを避ける）。条件は規約で示す。既存の送信制限は申請側だけ | なし |
| 公開サイト | 規約ページ `/terms/reports/` を承認後に追加。プライバシーポリシーの更新案は §3 | 承認後 |
| アプリ内の規約要約 | 第三者利用に触れていないため矛盾なし。承認版の規約本文は有効化 PR で同梱 | 承認後 |
| 注意 | 第12条は「利用条件の案内」で、運営者が法令上もつ権利の範囲でだけ条件を求める書き方にした。事実そのものには権利を主張しない。同意していない第三者に対する効力は法令による | — |

## 3. 整合性の確認（テキスト申請のみ）

| 項目 | 状態 | 対応 |
| --- | --- | --- |
| 規約候補 | 写真の記述を「提供していない」に統一。D2・D6 を反映 | 今回反映 |
| プライバシーポリシー（`site/privacy/`） | §5 が「v1 では報告を送信できない」のまま。**v1.1 の公開前に更新が必要** | `site/` は main へのマージで自動公開されるため、今回は変更しない。下の差し替え案を有効化 PR で反映する |
| `PrivacyInfo.xcprivacy` | その他のユーザーコンテンツ・デバイス ID・正確な位置（関連付けあり・追跡なし・アプリ機能）を宣言済み。写真はなし | **変更不要** |
| アプリ内表示 | 写真は `photoEvidenceEnabled:false` で入力手順ごと非表示（PR #493 で確認） | 変更不要 |

プライバシーポリシー §5 の差し替え案（有効化 PR で `site/privacy/index.html` に反映）：

> 5. 報告機能
> - v1.1 以降、場所の追加・状態の報告を送信できます。送信されるのは、選んだ項目、施設名または場所を特定できる名称（場所の追加では必須）、任意のメモ・確認日、
>   地図で指定し確認した位置、同意した規約の版です。写真は送信できません。
> - 不正対策のため Apple の App Attest で端末を認証し、鍵に由来する識別値を審査と不正対策に使います。アカウントは不要です。
> - 報告は審査され、採用された事実だけが公開されます。メモ・確認日・送信日時・識別値は公開しません。
> - 本文・位置などと、運営者がその報告について記録した修正内容は、受信後90日を基準に最小化します。削除のご相談は
>   問い合わせ窓口で受け付け、必要な場合は期限前に最小化します。詳しくは利用者報告規約をご覧ください。

## 4. App Store Connect の最終回答案（入力は承認後）

Apple の定義（[App privacy details](https://developer.apple.com/app-store/app-privacy-details/)、2026-12-24 取得）：
「収集」は、端末の外へ送り、リクエストをリアルタイムで処理するのに必要な時間を超えて読める状態で保存すること。
「アプリの機能」には、利用者の認証・不正防止・セキュリティ・カスタマーサポートが含まれる。関連付けは、アカウント・端末などを通じて利用者の身元と結び付くこと。

### 4.1 App Privacy（項目ごと）

**アプリから直接送信される情報（申請機能）**

| ASC の項目 | 収集 | 関連付け | トラッキング | 目的 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| 正確な位置情報 | はい | はい | いいえ | アプリの機能 | 申請時に利用者が地図で指定・確認した位置（小数点以下 5 桁）を審査のため保存し、受信後90日を基準に最小化する（処理の遅延や復元用履歴の扱いは規約第6条）。閲覧時の現在地は送らない |
| その他のユーザーコンテンツ | はい | はい | いいえ | アプリの機能 | 選択項目・施設名または名称（場所の追加では必須）・任意のメモ・確認日を審査のため保存する |
| デバイス ID | はい | はい | いいえ | アプリの機能 | App Attest の鍵 ID・公開鍵と、鍵に由来する申請者識別値を端末認証と不正防止に使う |

関連付けを「はい」にする理由：同じインストールからの申請を識別値で結び付けるため（規約第1条）。IP アドレスは送信制限の計算に
リクエスト内でだけ使い、鍵付きハッシュも含めて D1・ログに保存しない（`src/attest/challenge-budget.ts`）ので、IP 由来の項目は申告しない。

**サポートメールで受け取る情報（アプリ外のメールアプリ経由）**

| ASC の項目 | 収集 | 関連付け | トラッキング | 目的 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| カスタマーサポート | はい | はい | いいえ | アプリの機能 | 問い合わせ本文が Gmail に保存される |
| メールアドレス | はい | はい | いいえ | アプリの機能 | 送信者のアドレスが Gmail に保存される |

アプリ内の連絡先は `mailto:` で端末のメールアプリを開くだけで、アプリ自身は送信しない。Apple の任意開示の例外は「アプリの画面で
入力される」ことが条件のため当てはまらず、v1.0 と同じく申告する（v1.0 の回答案と同じ扱い）。

**申告しないもの**：写真または動画（写真の送信機能は提供しない）、おおよその位置情報・製品の操作・診断（v1.0 の確認結果のまま）、
解析目的、トラッキング。

`PrivacyInfo.xcprivacy` は、アプリから直接送る 3 項目（その他のユーザーコンテンツ・デバイス ID・正確な位置、関連付けあり・
トラッキングなし・アプリの機能）を宣言済みで、**変更不要**。サポートメールはアプリの通信ではないため manifest には書かない。

### 4.2 年齢区分

| 質問 | v1.0 | v1.1 |
| --- | --- | --- |
| ユーザー生成コンテンツ | いいえ | **はい** |
| アルコール、タバコ、ドラッグの使用または言及 | 頻繁 | 頻繁（変更なし） |
| その他 | `APP_STORE_CONNECT_ENTRY.md` §4 | 変更なし |

結果は引き続き 18+ の見込み（Apple が算出）。

### 4.3 審査メモ（v1.1 に追加する文）

```text
Version 1.1 adds place reports. Users can submit information about a smoking area (a new place, or that a listed
place still exists or has changed). Reports are never published immediately: each one is reviewed by the operator,
and a new place is published only after the operator records an independent check (an official source or an
on-site visit). The reporter's personal information and free-text notes are never published; only reviewed facts
are shown, labelled "MannerPath 利用者報告（審査済み）". Photo submission is not offered. Inappropriate or incorrect
information can be corrected or unpublished by the operator, place by place; users can report a problem with a
listed place from its detail screen ("Report information about this place") or contact mannerpath.support@gmail.com.
Reports use Apple App Attest; no account is required.
```

日本語の要旨：利用者は喫煙所の情報を申請できる。申請は即時公開されない。運営者の審査と独立確認が必要。投稿者の個人情報や
自由記述は公開しない。写真投稿機能は提供しない。不適切な情報や誤情報は場所ごとに訂正・非公開にできる。

審査メモと実際の運営者機能の対応：即時公開しない＝承認と `publish-accepted`・promotion を経た場所だけがタイルに入る（ADR-0014）／
独立確認＝新規地点の承認には独立確認の記録が必須（REPORTS_DB 0011）／個人情報・自由記述を公開しない＝成果物とタイルに
メモ・識別値が入らない（テストで確認）／訂正・非公開＝`spot-hold`／`spot-lift`（PR #495）／写真なし＝`photoEvidenceEnabled:false`。

### 4.4 UGC の審査要件（App Review Guidelines 1.2、2026-12-24 取得）との対応

| 1.2 の要件 | MannerPath の対応 | 判定 |
| --- | --- | --- |
| 投稿前に好ましくない内容を除外する方法 | すべての申請を運営者が審査し、承認したものだけを公開する。自由記述（メモ・入力された施設名）は公開しない。公開する名称は運営者が確認して入力したものだけ | 満たす |
| 不快な内容を報告する仕組みと迅速な対応 | 各場所の詳細画面の「この場所の情報を報告」と、サポートメール。問題のある場所は `spot-hold` で個別に非公開（PR #495） | 満たす（PR #495 のマージが前提） |
| 悪質な利用者をサービスから遮断できること | App Attest の鍵ごとの失効（`reports:moderate -- revoke-key <keyId> abuse`）、送信数の制限、申請の一括却下（`reports:bulk-reject`）。利用者どうしのやり取りや投稿者の表示はない | 満たす |
| 連絡先の公開 | アプリ内の連絡先とサポートページ（mannerpath.support@gmail.com） | 満たす |


| その他 | 変更 |
| --- | --- |
| 暗号化 | 変更なし |

## 5. 無料枠での運用可否（Cloudflare 公式情報、2026-12-24 取得）

| 項目 | 公式の条件 | 判定 |
| --- | --- | --- |
| Workers Free | 100,000 requests/日（00:00 UTC にリセット）、CPU 10 ms/リクエスト・Cron 1 回、Cron 5 個/アカウント、超過時はエラー 1027（課金なし） | 可。写真なし申請は P50 6 ms（2026-11-03 実測）。Cron は 1 個 |
| D1 Free | 5M rows read/日、100k rows written/日、500 MB/DB、5 GB/アカウント、Time Travel 7 日。超過時はクエリがエラー（課金なし） | 可。テキスト申請の規模では余裕がある |
| Rate Limiting binding | 公式ページにプランの制限の記載なし。period は 10 か 60 秒、場所ごとの近似 | 可（F10 PASS、2026-11-01 の実測） |
| WAF のレート制限ルール | Free は 1 ルール・10 秒・IP 単位。ゾーン（独自ドメイン）が前提で、`workers.dev` への適用は記載なし | 使わない（必須にしない） |

結論：**既存の設計のまま Workers Free で運用できる**。超過しても課金されず、受付が失敗するだけ。停止は `npm run production:v1-stop`。

## 6. 本番 migration の独立レビュー用資料（#490、適用はしていない）

### 6.1 対象

| DB | ファイル | sha256 | 導入した PR |
| --- | --- | --- | --- |
| REPORTS_DB | `services/api/migrations-reports/0012_report_corrections.sql` | `e48c7c88145d14056e2f2238694138631836ae101e1aefc898c484a200d8546b` | #493（ADR-0023） |
| DB | `services/api/migrations/0035_operator_spot_holds.sql` | `ff65f6c73430ca062931fba0863b795a52c3910c94a2852dcb87c1f99ab21da6` | #495（ADR-0024） |
| DB | `services/api/migrations/0034_community_reviewed_name.sql` | `49d793d89614686474930e986048a67fbcfcd14802d135803de46676027b1e6a` | #493（ADR-0023） |

差分の確認：`git show 4bca605 -- services/api/migrations-reports/0012_report_corrections.sql services/api/migrations/0034_community_reviewed_name.sql`

本番で同時に適用する既存のレビュー済み migration（REPORTS_DB 0004〜0011、DB 0031〜0033）は 2026-11-06 にレビュー済み
（`PRODUCTION_MIGRATION_REVIEW_2026-11-06.md`）で、今回の対象外。

### 6.2 内容

- **0012**：テーブル `report_corrections`（PK `operation_id`、`report_id` は ON DELETE CASCADE）、インデックス 1（主キーの自動インデックスを含めると 2）、トリガー 4。
  - `report_corrections_premise`：未最小化・期限前・未キュー・pending/needsInfo の申請にだけ挿入できる
  - `report_corrections_no_replace`：同じ `operation_id` の上書きを拒否
  - `report_corrections_only_clear`：更新は最小化（値を NULL・`cleared_at` を設定）だけ
  - `report_corrections_minimize`：`reports.redacted_at` が設定されたら値を消去
- **0034**：`community_reconciliation_applications` に NULL 可の `display_name`（1〜60 文字、`,` `"` 制御文字なし）を追加し、
  変更を拒否するトリガーを 1 つ追加。

### 6.3 検証結果

| 確認 | 結果 |
| --- | --- |
| 破壊的な文 | DROP・DELETE・RENAME・列の変更なし（`grep -ciE "drop\|delete from\|rename"` が 0） |
| 既存の版の上に適用 | 使い捨て DB（0001〜0011／0001〜0033 を適用済み）に適用：`integrity_check ok`、`foreign_key_check` 0 件。オブジェクト数は REPORTS_DB でテーブル 22→23・インデックス 43→45・トリガー 75→79、DB でトリガー 437→438 |
| データありの動作 | `test/report-corrections.test.ts`（7 件）：修正・再送・承認後の拒否・最小化・名称の反映・名称なし・修正後の位置での重複候補 |
| 全体 | `make api-validate` 成功（1583 件＋102 件） |

### 6.4 既存 DB への影響

- 既存の行・列・制約は変更しない。0034 の列は NULL で追加されるため、既存の申請はすべて「名称なし」として従来どおり動く。
- 0012 のトリガーは新しいテーブルへの書き込みと、`reports.redacted_at` の更新後にだけ動く。既存の最小化処理には、
  対象の申請に修正がある場合だけ UPDATE が 1 回加わる。
- 0034 のトリガーは `display_name` の UPDATE だけを拒否する。既存のコードはこの列を更新しない。

### 6.5 ロールバック方針

- 旧 Worker は新しいテーブル・列を参照しないため、Worker だけを戻せばよく、スキーマは残したままで動く（推奨）。
- スキーマも戻す場合は、適用前に控えた D1 Time Travel の位置へ戻す（Free は 7 日以内）。適用後に受け付けた申請も消えるため、受付開始前に限る。
- DROP による手動の巻き戻しは行わない（REPORTS_DB は破壊的な文を置かない方針）。

### 6.6 0035（PR #495）

- **内容**：テーブル `operator_spot_holds` とトリガー 5（追記のみ・前提・解除のみ・削除禁止・`tile_snapshot_spots` への再掲載の拒否）。
  0033 と同じ方法で、promotion の 3 つの空ターゲット検査トリガー（`promotion_bootstraps_empty_target`、
  `promotion_multi_bootstraps_empty_target`、`promotion_v4_empty_target`）を DROP して、新しいテーブルを加えて作り直す。
  **DROP TRIGGER は 0035 で唯一の DROP**で、データは変わらない。
- **検証**：`make api-validate`（1586 件＋102 件）。空ターゲット検査が全 73 テーブルを含むこと、新しいテーブルに 1 行あるだけで
  bootstrap が拒否されること、0030〜0035 をデータありの DB に適用できること（`area-migration-populated.test.ts`）、
  非公開の動作（`community-activation.test.ts`）。
- **既存 DB への影響**：新しいテーブルは空で作られる。タイル公開の候補条件に「有効な非公開がない」が加わるが、行がない限り結果は同じ
  （golden の出力はテーブル一覧に空の `operator_spot_holds` が加わるだけ）。
- **ロールバック**：旧 Worker はこのテーブルを参照しない。非公開を記録した場合は、本番には promotion で反映されるだけで、
  本番 DB に非公開の行は送られない。
- **sha256**：`ff65f6c7…21da6`（Codex の承認値と一致）。

### 6.7 独立レビューで行うこと

> **2026-12-24 完了**：Codex（Lane 2）が 0012・0034・0035 を技術的に承認し、承認した SHA-256 とファイルの一致を確認して
> `production-migration-review.json`（14 件）と `EXPECTED_PENDING` に記録した（PR #495、#490）。これは本番への適用の承認ではない。

1. 6.1 のファイルの sha256 を確認し、内容を読む
2. 結果を `services/api/release/production-migration-review.json` に追加する（`database`、`name`、`sha256`、`verdict`、`reviewedBy`）
3. `services/api/scripts/production-v1-check.ts` の `EXPECTED_PENDING` に `0012_report_corrections.sql`（REPORTS_DB）と
   `0034_community_reviewed_name.sql`・`0035_operator_spot_holds.sql`（DB）を追加し、関係するテストを更新する
4. 本番の未適用一覧は最後に 2026-11-05 に読み取りで確認したもの。本番の作業の前に `before-db` で照合する

## 7. 本番準備の手順（すべて別の本番操作の承認が必要）

`services/api` で実行する。各段階で `npm run production:v1-check -- --stage <段階>` が PASS の場合だけ次へ進む（`V1_PRODUCTION_INTAKE.md` §4〜§5）。

1. 独立レビューを記録する PR（§6）と、規約承認を反映する PR（`docs/COMMUNITY_LAUNCH_CHECKLIST.md` B：承認版の規約、`COMMUNITY_PUBLICATION`、アプリ同梱の規約、プライバシーポリシー §5、`/terms/reports/`）をマージする。
2. `npm run production:v1-plan` を実行し、生成された `.wrangler/production-v1/worker.jsonc` を読む（R2 なし、registration paused、Cron `2-57/5 * * * *`、`REPORT_RETENTION=cleanup`）。
3. D1 Time Travel の位置を両 DB で控える → `--stage before-db`。
4. migration 適用：REPORTS_DB 0004〜0012、DB 0034〜0035（DB 0031〜0033 は 2026-12-20 の GREEN で適用済み）→ `--stage after-db`。手順は `V1_1_RELEASE_RUNBOOK.md`。
5. Secret（対話で入力し、ファイルやログに残さない）：`REPORT_SUBMITTER_PEPPER`、`RATE_LIMIT_KEY_PEPPER`。`npx wrangler deploy -c .wrangler/production-v1/worker.jsonc` → `--stage after-deploy`。受付はまだ閉じている。
6. 受付開始（運営者の最終承認後）：`REPORT_APP_ATTEST_APP_ID` を設定し、`REPORT_REGISTRATION=enabled` でデプロイ → `--stage after-intake`。
7. 監視：最初の 7 日は毎日 Workers Metrics（CPU・`exceededCpu`・429・5xx）、D1 の使用量、Cron の成否を確認する。停止基準に当たれば `npm run production:v1-stop`。

## 8. #492 実機確認（最小）

署名済み 1.1 (9)（TestFlight）を実機で 1 回だけ確認する。受付を開始した本番か、同じ設定の staging のどちらかで行う。

1. 場所を追加 → 規約に同意 → 送信。写真の入力がないこと、送信完了が表示されることを確認する
2. 管理ツールで、位置か名称を修正 → 独立確認を記録 → 承認
3. `npm run reports:moderate -- publish-accepted <運営者名>` → promotion
4. アプリの地図に、運営者が定めた名称（または名称なし）と「利用者報告（審査済み）」の出典で表示されることを確認する

## 9. 運営者の判断が必要な事項（一括）

1. 修正後の規約全文（`REPORT_TERMS_CANDIDATE.md`）を承認するか。版は正式承認日、施行日は受付開始日（承認時に確定）
2. PR #495（個別非公開・期限前の最小化）のマージと、0035 を含む migration の独立レビュー
3. App Privacy・年齢区分・審査メモ（§4）は方針決定済み。入力は公開準備の最後に行う
4. 本番の作業（migration 適用・Secret・デプロイ・受付開始）を、規約承認・独立レビュー・実機確認のあとに実施するか
