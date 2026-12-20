# 金沢 第1バッチ 本番昇格計画（2026-12-20・ローカル予行演習済み・本番未実行）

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
