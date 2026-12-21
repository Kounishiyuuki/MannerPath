# 金沢 第1バッチ 本番昇格計画と実施記録（2026-12-20・本番反映済み）

この文書は計画と予行演習の記録。**本番への書き込みは行っていない。** 実行には運営者の G5 承認記録と、本番書き込みの承認が別途必要。
手順の本体は [ID_PRESERVING_PROMOTION_RUNBOOK](ID_PRESERVING_PROMOTION_RUNBOOK.md)。

## 対象（8ソース・8地点）

| 段階 | ソース | 地点名（公開名） | 位置 | 利用条件 |
| --- | --- | --- | --- | --- |
| 1 | `kassen-nomura-smoking-places` | 割鮮のむら 店外喫煙スペース | areaApproximate（施設） | unknown |
| 1 | `kanazawa-artvillage-smoking-places` | 金沢市民芸術村 大和町広場 園路喫煙場所 | areaApproximate | unknown |
| 1 | `kkr-kanazawa-smoking-places` | KKRホテル金沢 喫煙所（1階・3階） | areaApproximate | unknown |
| 2 | `hotel-sanraku-kanazawa-smoking-places` | 金沢白鳥路 ホテル山楽 喫煙スペース（エントランス付近屋外・地下駐車場） | areaApproximate | unknown |
| 2 | `smile-hotel-kanazawa-nishiguchi-smoking-places` | スマイルホテル金沢西口駅前 喫煙スペース | areaApproximate | unknown |
| 2 | `route-inn-kanazawa-ekimae-smoking-places` | ホテルルートイン金沢駅前 喫煙スペース（1F） | areaApproximate | unknown |
| 2 | `hotel-vista-kanazawa-smoking-places` | ホテルビスタ金沢 喫煙ブース（2F） | areaApproximate | unknown |
| 2 | `manten-kanazawa-ekimae-smoking-places` | 金沢マンテンホテル駅前 喫煙室（1F） | areaApproximate | unknown |

対象外: ドーミーイン金沢（規約第11条6項の疑義が未解消）、地番点の5施設（`PARCEL_TERMS_REVIEW` 未記録）。

マンテンは 2026-12-20 に fixture を **1F のみ**へ絞った（4F・7F は客室階）。CSV SHA-256 `cc187625…`。

## 予行演習の結果（2026-12-20、ローカルのみ）

入力: 本番 `DB`（`mannerpath-production`、`ffbaea1e…`）の `wrangler d1 export --remote`。Worker の稼働版 `893b2548…`（2026-10-05）の `env.DB` 結合と一致することを確認した。REPORTS_DB はエクスポートしていない。
エクスポートは scratch に置き、リポジトリには入れない。リリースが受理または中止されたら削除する。

| 確認項目 | 結果 |
| --- | --- |
| 本番の現状 | 513地点・6ソース・migration 0030 まで |
| リポジトリとの差 | migration **0031〜0033 が本番に未適用**。予行演習ではエクスポートのコピーにローカルで適用した |
| 段階1 | `--expect-added 3` 通過。preserved 513 → published 516。bundle digest `5bd8ca4c…`、verify・apply-local 完了 |
| 段階2（段階1の GREEN の上で実行） | `--expect-added 5` 通過。preserved 516 → published 521。bundle `567e8f94…`、plan `bd8f1478…` |
| 既存513地点 | ID は全件保持。欠落 0、タイル内容の変化 0（タイルエントリを JSON で比較） |
| 追加分 | 8地点・8ソース。すべて `locationPrecision=areaApproximate`、`accessType=unknown`、`openingHours.status=none` |
| 出典 | 8ソースとも `kind=operator`。出典文に運営者ページ・ABR・「ピンは施設の代表点」を明記。ライセンス名は空（factReference であって、オープンライセンスではない） |
| 詳細 API | **未確認**。タイルの JSON だけを比較した。ローカル Worker を GREEN に向けた `GET /v1/spots/<id>` は実行していない |

ツールの修正: D1 のエクスポートは DDL 内の `--` コメントを落とすため、スキーマ比較が必ず不一致になっていた。`promotion-id-preserving.ts` の比較で、コメントと括弧の内側の空白を無視するようにした。それ以外の判定は変えていない。

## 本番での順序（それぞれ承認が必要）

1. **G5 承認記録**: 運営者が8ソースの権利判断（[承認候補表](KANAZAWA_BATCH1_CANDIDATES.md)）を承認したあとで作成する。
2. **Worker とスキーマ**: 本番の Worker は 2026-10-05 版のまま。GREEN（新しい D1）は main の migrations（0033 まで）で作るので、GREEN を読む Worker も main の版をデプロイする必要がある。デプロイ前に `PRODUCTION_ADMIN_GATE_PROCEDURE` の差分確認を行う。
3. 当日の再エクスポートを使い、上の段階1→段階2を実際に実行する。`--expect-added` は当日の dry run の値を使う。
4. GREEN へインポートし、runbook の比較 SQL で BLUE と照合する。
5. `DB` を GREEN に切り替えてデプロイし、公開 API でタイルと詳細を確認する（金沢駅周辺の z14 タイル・8件の `/v1/spots/<id>`）。

## 失敗時の復旧

- BLUE（現在の本番 DB）にはこの手順で書き込まない。失敗したら `DB` の結合を BLUE に戻して再デプロイする。
- BLUE の Time Travel bookmark を事前に記録する（BLUE に誤って書き込んだ場合のみ使う）。
- リリースが受理されるまで BLUE を残す。

## G5 承認記録（2026-12-20）

運営者（メンテナー）が 2026-12-20 に、次の8ソースについて ADR-0018 D-R の限定的な factReference による掲載を承認した。
**施設側から個別の掲載許諾を得た記録ではない。**

対象：割鮮のむら、金沢市民芸術村、KKRホテル金沢、ホテル山楽、スマイルホテル金沢西口駅前、
ホテルルートイン金沢駅前、ホテルビスタ金沢、金沢マンテンホテル駅前。

承認の条件（維持する）:
- 施設の目安位置（`areaApproximate`）として掲載する。
- 利用条件が不明なものは一般利用可能と断定しない（`accessType=unknown`）。
- マンテン駅前は1Fのみ。
- 文章・画像・地図・ロゴを転載しない。
- 出典と位置情報（ABR・公共データ利用規約1.0）の表示を維持する。
- 公開直前に情報源を再確認する：2026-12-20 に `npm run source:health -- --live --repository-reviewed --source=<id>` を8件とも実行し、すべて `ok`。

除外したもの：ドーミーイン（規約 第11条・第12条）と、地番規約の確認待ちの5施設。

## 実施記録（2026-12-20）

- 計画からの変更：2段階に分けず、8ソースを1回で昇格した。
  - 理由：8件とも新しいタイルに入り、既存81タイルは変わらない。そのため ADR-0005 の revision ゲートも満たす。切り替えも1回で済む。
- 基準データ：本番 DATA DB を再エクスポートした。SHA-256 `5c65659a…6f38` で、予行演習時のエクスポートと同一。513地点 / 6ソース / migration 0030。
- ローカルでの準備：
  - エクスポートの複製に 0031〜0033 を適用した。
  - `promotion:id-preserving --expect-added 8` → preserved 513 / published 521 / tiles 86。
  - bundle `7b93496e27f8ab63fba5a7c98cf01d44b5aede9933e04f8426ea072ffecfe7e1`（2 chunks）
  - plan `eb03b5ea13a3b58cb1327cc248bbce3e96ce9aee879d9d1b2b54a4162e7c87bf`（4 files）
  - verify、apply-local、verify-import-plan はいずれも成功。
  - 既存地点の SQL チェック：0/0/0。
  - 品質解析：failedChecks 0。
  - runbook の DTO・revision 比較：`verified`。0030 のスキーマは現行コードで読めないため、比較の基準には migration 済みの複製を使った。
- GREEN：
  - D1 `mannerpath-production-green-20261220`（`9908396f-5c6f-4872-b0bf-03e03f405aad`）を作成した。
  - migration 0001〜0033 を適用し、plan を順にインポートした。readiness は `completed`。
- 切り替え前の検証：
  - 一時的な確認用 Worker（DB=GREEN のみ、REPORTS_DB・R2・cron なし）を立て、現行本番（BLUE）と HTTP で比較した。
  - 81タイルの spots と sources に差分なし。513件の詳細 API の応答がバイト一致。新規8件は詳細 API が 200。
  - 確認用 Worker は比較の後に削除した。
- Worker の差分（`ae3bd0a` 付近の 2026-10-05 版 → `d5030d7`）：
  - 変数 `REPORT_REGISTRATION=paused` を追加した（より制限的）。
  - `/v1/config` の report schema が 2 から 3 に変わった。v1.0 の Release ビルドは申請機能がオフなので、閲覧には影響しない。
  - production の secrets はゼロのため、App Attest は unsupported のままで、`reports.available=false`。
  - cron なし。REPORTS_DB の結合と migration は変更していない。
- 依存関係の注意：
  - ローカルの `node_modules` は hono 4.13.8 で、lockfile は 4.13.16 だった。
  - 4.13.8 では GHSA-h7mg-cq63-vhpq のテストが失敗する。
  - デプロイ前に `npm ci` で 4.13.16 にそろえた。デプロイは必ず `npm ci` の後に行うこと。
- 切り替え：
  - `wrangler deploy --env production` で、コードと DB の結合を1回のデプロイで変更した。
  - バージョン `87ed9a3d-dd60-4712-8e9e-1720e245f4b3` が 100%。
- 切り替え後の確認：
  - 86タイル・521件の詳細が、検証済みの GREEN と一致した。
  - `release:data-audit`（既存81タイル）は rc=0：6ソースで 344+17+3+114+32+3 = 513。
  - 新規8件はすべて `areaApproximate`、access unknown、出典と ABR の表示あり。
  - `/v1/readiness` は completed。`/v1/config` は `reports.available=false`。
  - App Attest challenge と report の POST はどちらも 503。
- `release:data-audit` の制約：すべてのソースに licenseName と licenseUrl を要求する。factReference のソースはライセンスが null なので、86タイル全体の監査は "Missing source attribution" で停止する。ツール側の更新が別途必要。
- 復旧の手順：
  - 旧 Worker バージョン `893b2548-0871-4d75-ad20-369ab42911c6` と、BLUE `mannerpath-production`（`ffbaea1e…`、migration 0030）の組み合わせに戻す。
  - BLUE の Time Travel bookmark：`000000d4-00000000-00005147-c82f756c0cab9d7afb5de9e4eda2d5ec`。
  - 戻すコマンド：`npx wrangler rollback 893b2548-0871-4d75-ad20-369ab42911c6 --env production`。旧バージョンは BLUE に結合しているので、この1コマンドで戻る。
  - BLUE は、リリースが受理されるまで削除しない。
