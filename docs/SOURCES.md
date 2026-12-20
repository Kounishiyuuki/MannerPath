# Source Registry

Every data source must be registered here before its data is published (`DATA_POLICY.md`, ADR-0006).

Rules:

- Do not fill in license details from memory or assumption. Copy them from the source's own published terms and link to them.
- Any field not yet reviewed is written `unreviewed`. A source with any `unreviewed` license field is not published.
- OSM-derived data is not published until ODbL obligations are reviewed (`DATA_POLICY.md`).

## Template

| Field | Value |
|---|---|
| Source ID | |
| Name | |
| Kind | municipal / operator / osm / userReport |
| Dataset URL | |
| License name | unreviewed |
| License URL | unreviewed |
| Required attribution text | unreviewed |
| Redistribution to clients allowed | unreviewed |
| Modification/derivation allowed | unreviewed |
| Share-alike obligations | unreviewed |
| Observation date available | per-record / dataset-level / none |
| Reviewed by / date | |
| Publication status | blocked / approved |

## Registered sources

### OpenStreetMap

| Field | Value |
|---|---|
| Source ID | `osm` |
| Kind | osm |
| License name | ODbL 1.0 (https://opendatacommons.org/licenses/odbl/1-0/) |
| Redistribution to clients allowed | unreviewed — requires legal review (ADR-0010 decision 1); tiles/API assumed to be databases |
| Share-alike obligations | unreviewed — ODbL §4.4/§4.6 apply to any published Derivative Database; reach into the canonical DB is why architecture A is rejected (ADR-0010) |
| Allowed use now | reference-only (ADR-0010 decision 3): no OSM value is stored, published or used as attenuation |
| Publication status | blocked (ADR-0010: legal review required before adoption) |

### MannerPath 利用者報告（審査済み） — community reconciliation (Issue #123)

| Field | Value |
| --- | --- |
| Source ID | `mannerpath-community-reports` |
| Kind | userReport |
| Dataset URL | none: each release is the sanitized artifact of one applied community reconciliation application (`services/api/src/pipeline/community-adapter.ts`, migration 0020) |
| License name | none yet. Consent is now recorded per report against a reviewed terms version (`docs/legal/REPORT_TERMS_DRAFT.md`, migration 0021), but that document is a **draft** awaiting legal/maintainer approval (Issue #124) |
| Required attribution text | none reviewed |
| Redistribution to clients allowed | **no**: not until Issue #124 is resolved |
| Observation date available | none. Report dates are personal and minimized after 90 days (ADR-0007 §4), so `lastVerifiedAt` stays unknown |
| Completeness | partial, additive: each release is one application, no release supersedes another, and none is current |
| Reviewed by / date | Issue #123, 2026-09-30 |
| Publication status | **blocked**. It is resolved into canonical spots and visible to cross-source review once approved, but it is excluded from tiles, spot detail and promotion. Even once approved, a community spot publishes only on reports consented under a `granted` terms version (ADR-0006 amendment 2026-09-30) |
| Evidence tiers (ADR-0012) | `communityReported` (one moderated, consented report with an explicit known spot type) and `communityVerified` (≥ 2 independent submitters, or an independent `exists` confirmation). Artifact v3 (`community-artifact-csv.v3`) also carries the agreed structured claims (type, subtype, access, host, environment, tobacco); free text never. When Issue #124 is granted this entry needs its license name/URL (the granted terms) and attribution wording, like every published source |


#### Approval candidate — NOT in effect (Issue #124, Issue #150)

What this entry becomes when a maintainer approves `docs/legal/COMMUNITY_PUBLICATION_DECISION.md`. The values are
derived in code from `COMMUNITY_PUBLICATION` (`services/api/src/reports/community-publication.ts`); the activation PR
replaces the rows above with these and records the reviewer and date. Until then the status above (**blocked**) holds.

| Field | Candidate value |
| --- | --- |
| License name | `MannerPath 利用者報告規約 (<approved version>)` — the approved report terms, `docs/legal/report-terms/<version>.md` (candidate text: `docs/legal/REPORT_TERMS_CANDIDATE.md`) |
| License URL | the public URL of the approved terms (`COMMUNITY_PUBLICATION.termsUrl`; maintainer input) |
| Required attribution text | `MannerPath 利用者報告（審査済み）` — no contributor names or IDs. Sent as `sources[].attributionText`, so tiles, spot detail, iPhone and Watch show the same text |
| Redistribution to clients allowed | yes, for reviewed facts from reports consented to the approved version only (terms §4.1). Third-party reuse: per terms §4.2, maintainer input |
| Modification/derivation allowed | yes: normalization, structured claims, merging, format conversion (terms §2, §4.1) |
| Share-alike obligations | none (MannerPath's own terms, not a share-alike license) |
| Observation date | none. `lastVerifiedAt` stays unknown; `lastReviewedMonth` is the month the review applied (ADR-0012) |
| Evidence tiers | `communityReported` (one moderated report) / `communityVerified` (≥ 2 independent submitters, or a reviewed independent confirmation; shown as visited-confirmed), always distinct from official/operator |
| Not covered | reports without consent, reports consented to `report-terms.2026-09-30.draft`, notes and every personal field (terms §5) |
| Publication status | approved — **only** after the maintainer decision; reversible by `state: "suspended"` (rollback) |

### 台東区 公衆喫煙所 (Taito City public smoking areas)

Research and evidence: `docs/research/2026-09-launch-dataset-and-tile-zoom.md`. Fixture and provenance: `services/data-pipeline/fixtures/taito-public-smoking-areas/`.

| Field | Value |
|---|---|
| Source ID | `taito-public-smoking-areas` |
| Name | 台東区 公衆喫煙所 |
| Kind | municipal |
| Dataset URL | https://www.city.taito.lg.jp/kusei/online/opendata/seikatu/shisethutizujouhou.html (file reviewed: `shisethutizujouhou.files/20260818_koshukitsuenjo.csv`, 令和8年8月18日時点) |
| License name | クリエイティブ・コモンズ 表示 4.0 国際 (CC BY 4.0), as stated on the dataset page |
| License URL | https://creativecommons.org/licenses/by/4.0/legalcode.ja (linked from the dataset page) |
| Required attribution text | The open-data terms page prescribes four display elements, in this order, joined by spaces or punctuation: 1. `台東区` (「「台東区」と表示してください。」) 2. `CC-BY表示4.0国際` (「「CC-BY表示4.0国際」と表示してください。」) 3. `本作品の内容について、台東区は一切保証しないものとする。` 4. `元データ` + the original-data URL. No dataset title is prescribed, and none is added. CC BY 4.0 §3(a) also applies. **Approved wording**, sent verbatim as `sources[].attributionText`: `台東区 CC-BY表示4.0国際 本作品の内容について、台東区は一切保証しないものとする。 元データ https://www.city.taito.lg.jp/kusei/online/opendata/seikatu/shisethutizujouhou.files/20260818_koshukitsuenjo.csv` |
| Original-data URL used in the attribution | The release file the data was imported from (`shisethutizujouhou.files/20260818_koshukitsuenjo.csv`) — 元データ means the data itself. The landing page above stays catalog/dataset metadata. A new release changes this URL together with the imported file |
| Redistribution to clients allowed | Page: 「自由に利用・改変できます」. CC BY 4.0 §2(a)(1) grants the right to share |
| Modification/derivation allowed | Page: 「二次著作物を自由に作成可能です」 |
| Share-alike obligations | None in the CC BY 4.0 license text |
| Observation date available | dataset-level (時点 date in the page label and file name); none per record |
| Reviewed by / date | Claude Code (AI-assisted research), 2026-09-20; terms and display example re-verified against the official pages 2026-09-20 (Issue #22). Approved by the maintainer's merge of the Issue #22 PR |
| Publication status | approved |

### 台東区 公衆喫煙所ウェブマップ・一覧 — **not a registered source** (conflict reference only)

台東区 publishes the same list a second time as an ordinary ward web page,
`https://www.city.taito.lg.jp/kenchiku/machibika/kosyu/webmap.html` (更新日 2026年9月4日, labelled
令和8年8月18日現在). It is **not** registered above and never will be under these terms.

| Field | Value |
|---|---|
| License name | **no reviewed reuse permission found**. The page sits outside the ward's open-data catalog, carries no CC BY notice and no link to a license; its footer states only `©台東区` |
| Redistribution to clients allowed | unreviewed |
| Modification/derivation allowed | unreviewed |
| Checked | 2026-09-21 (Issue #42), against the live page |
| Publication status | **not a source**: no value from this page is stored as canonical data or served to a client |

This repository draws no conclusion about what this page's terms permit; that review has not been
done. Under the rule above ("a source with any `unreviewed` license field is not published") and
`docs/DATA_POLICY.md`, MannerPath therefore does not redistribute content from this page.

How it is used instead (ADR-0006, 2026-09 Issue #42 amendment): the page is a reviewed **conflict
reference**. Where it contradicts or qualifies the CC BY release we import, that contradiction is
recorded as a dated attestation in `services/api/src/pipeline/taito-list-page.ts`, bound to one
exact release fingerprint, and its only permitted effect is **subtractive** — downgrade hours to
`unparsed`, mark a spot `temporarilyClosed`, or withhold a spot from publication. It can never add,
raise or correct a canonical value, and the page's own wording, times and coordinates are neither
stored nor published. Each applied weakening is recorded in `spot_field_attenuations` with the
attestation version, the reference, the check date and the reviewed release fingerprint.

Registry mechanics (ADR-0006, 2026-09 Issue #22 amendment): this entry is mirrored in code as a
reviewed registry constant (`services/api/src/pipeline/registry.ts`). A fresh or local database gets
the row with this status and attribution; a database that still holds the older `blocked` row is
upgraded deliberately with `npm run local:registry`. A source that is not in that list can be
neither registered nor approved by importer code — approval stays a repository change reviewed in a
PR, and the publish step plus the D1 publication trigger still gate on `sources.publication_status`.

### 大阪市指定喫煙所（マップナビおおさか）

Reviewed directly against the publisher's dataset page, its actual CC-BY image link and the
linked legal code on 2026-09-28. Neither search snippets nor third-party catalog metadata approve
this source. Raw fixture and detailed mapping: `services/data-pipeline/fixtures/osaka-designated-smoking-areas/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `osaka-designated-smoking-areas` |
| Name / publisher | 大阪市指定喫煙所（マップナビおおさか） / 大阪市、計画調整局 企画振興部 統計調査担当 (dataset-page owner); smoking-location listing: 環境局 |
| Kind | municipal |
| Dataset URL | https://www.city.osaka.lg.jp/toshikeikaku/page/0000250227.html — item 14, 施設情報ポイントデータ（環境・リサイクル） |
| Original-data URL | https://www.mapnavi.city.osaka.lg.jp/osakacity/osakacity/opendatafile/map_1/CSV/opendata_1012.csv |
| License name | CC BY 2.1 JP (表示 2.1 日本). The page says CC-BY; its license image links to `http://creativecommons.org/licenses/by/2.1/jp/`. This source-specific link controls; do not substitute the general site's CC BY 4.0-compatible terms |
| License URL / original terms | https://creativecommons.org/licenses/by/2.1/jp/ ; https://creativecommons.org/licenses/by/2.1/jp/legalcode |
| Redistribution to clients allowed | Yes, legal code §3(1), §3(3), §3 final paragraph: reproduction, distribution and public transmission in present/future formats, subject to §5 |
| Modification/derivation allowed | Yes, §3(2); extraction and normalization disclosed in attribution. No implication that Osaka City authored or endorses the derived output |
| Share-alike obligations | No share-alike requirement. §4 directly licenses source content to recipients; §5(3), (6), (7) retain the source's rights and forbid conflicting restrictions/technical protection. This does not relicense the entire combined database |
| Required attribution text | §5(2), (5), (8): license URI, notices, original author, supplied title and source URI, and credit for use in derivatives. Publisher disclaimer is retained verbatim. **Approved wording**: `出典：大阪市「マップナビおおさか 施設情報ポイントデータ（環境・リサイクル）」 https://www.city.osaka.lg.jp/toshikeikaku/page/0000250227.html 元データ https://www.mapnavi.city.osaka.lg.jp/osakacity/osakacity/opendatafile/map_1/CSV/opendata_1012.csv CC BY 2.1 JP https://creativecommons.org/licenses/by/2.1/jp/ 本ページに掲載しているデータの使用で生じた結果等については、大阪市は一切の責任を負いません。MannerPathが大阪市指定喫煙所を抽出・正規化して作成。` |
| Geographic scope | Osaka City; only rows whose category is 環境・リサイクル and both 分類 columns equal 大阪市指定喫煙所. Partial coverage, not an exhaustive claim |
| Update date/frequency | Dataset-page update 2026-03-31; CSV category first listed 2014-01-17, updated 随時. The publisher says CSVs regenerate the day after Mapnavi information changes. Retrieved file HTTP Last-Modified: 2026-09-26 14:06:05 GMT; none of these dates establishes observation time |
| Observation date available | none. `observedOn` and published `lastVerifiedAt` are NULL; fetch and HTTP metadata remain separate |
| Coordinate availability | CSV 経度/緯度, decimal degree JGD2011, map-icon positions (publisher's note for items 1–30). Used directly at map-display accuracy; not a surveyed entrance or geocoded host coordinate |
| Automation suitability | Machine-readable UTF-8 CSV, no login, stable official download URL, automatic upstream regeneration. Suitable for deterministic ingest. Publication is restricted to the reviewed SHA/URL/NULL date and 344 selected records; no scheduled refresh and no cross-release matching enabled |
| Reviewed release | SHA-256 `f58b62791396bc46ceca436a7c4ad598520a5c9dd4162b37723ef519399e69ce`, 242493 bytes; 524 raw rows → 344 designated-smoking observations/spots. Other 126 information-provided smoking venues and 54 recycling businesses remain raw only |
| Reviewed by / date | Codex, AI-assisted primary-source review, 2026-09-28, under the maintainer's second-source implementation instruction. Repository approval is reviewable in this branch; no remote database or deployment is changed |
| Publication status | approved for the pinned first release and selected scope; changed content requires another review |

The City's separate [smoking-location page](https://www.city.osaka.lg.jp/kankyo/page/0000607135.html)
(2026-09-08) distinguishes designated locations from information-provided venues and explains that
designated locations are free and usable without patronizing the host. It supports the scope
review; no values or schedules are copied from that page. Its map infrastructure and linked
third-party business URLs are not ingested. The raw CC BY CSV is the sole value source.

### 江東区 公共喫煙所一覧（駅前）

Reviewed 2026-09-29 after the [23-ward survey](research/2026-09-29-tokyo-n1-source-survey.md).
Raw evidence and detailed mapping: `services/data-pipeline/fixtures/koto-station-smoking-areas/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `koto-station-smoking-areas` |
| Name / publisher | 公共喫煙所一覧（駅前） / 江東区、環境保全課 |
| Kind | municipal |
| Official source URL | https://www.city.koto.lg.jp/380301/machizukuri/sekatsu/undo/45122.html — ordinary current-operation reference only; no values imported from it |
| Dataset URL | https://catalog.data.metro.tokyo.lg.jp/dataset/t131083d0000000061 |
| Raw data URL | https://www.opendata.metro.tokyo.lg.jp/koto/131083_237_public_smoking_area_station.csv |
| License name / applicability | CC BY 4.0. The ward's https://www.city.koto.lg.jp/012107/koto_opendata.html explicitly publishes via Tokyo catalog and requires its terms. The publisher's scoped package API https://catalog.data.metro.tokyo.lg.jp/api/3/action/package_show?id=t131083d0000000061 declares CC-BY-4.0 and binds this exact resource. Catalog HTML returned 403, so original publisher API evidence is retained. This does not extend a license to ordinary ward HTML |
| License URL / original terms | https://creativecommons.org/licenses/by/4.0/legalcode.ja ; https://portal.data.metro.tokyo.lg.jp/terms/ §2 |
| Redistribution to clients allowed | Yes, Tokyo terms §2 and CC BY 4.0 §2(a)(1)(A), subject to attribution and notices |
| Modification/derivation allowed | Yes, Tokyo terms §2(1)(イ), CC BY 4.0 §2(a)(1)(B); disclose changes and do not imply government authorship/endorsement |
| Share-alike obligations | None; retain source rights and do not impose conflicting downstream restrictions (CC BY §2(a)(5), §3) |
| Required attribution text | Tokyo's modified-work example plus source/license URI and change disclosure: `このデータベースは、以下の著作物を改変して利用しています。公共喫煙所一覧（駅前）、東京都・江東区、クリエイティブ・コモンズ・ライセンス 表示4.0国際 https://creativecommons.org/licenses/by/4.0/ 元データ https://www.opendata.metro.tokyo.lg.jp/koto/131083_237_public_smoking_area_station.csv MannerPathが抽出・正規化して作成。コンテンツ提供者は内容を保証せず、利用により生じた損害について責任を負いません。利用規約 https://portal.data.metro.tokyo.lg.jp/terms/` |
| Geographic scope / completeness | 江東区の駅前公衆喫煙所3地点のみ。Partial, not all ward smoking places; excludes park resource, designated private locations and cooperation venues |
| Update cadence | Official package 更新頻度: 随時; no SLA. Resource metadata date 2025-03-17 JST, HTTP Last-Modified 2026-01-15. These are not observation dates |
| Observation date available | none; `observedOn` and `lastVerifiedAt` NULL. Fetch/check date never substitutes |
| Coordinate semantics | Explicit 緯度/経度 decimal site points paired with smoking names, not inferred host/business locations. Datum, accuracy and entrance positioning **unstated** in publisher CSV/catalog/spec. Supplied values used directly under the existing WGS84-compatible display-lat/lon convention; compatibility is an implementation assumption, not verified publisher CRS or entrance precision. No geocoding |
| Automation suitability | Stable named official CSV URL, unauthenticated GET succeeds, 314 bytes CP932/Shift_JIS. Exact header decoder/parser and pinned first-release gate. No `refreshTarget`; automatic checks and repeated-release behavior require further review |
| Current operation | 2026-02-04 ordinary official page identifies all three CSV sites; no station conflict found in 2026-09-29 review. No ordinary-page wording, hours or coordinates enter canonical data |
| Reviewed release | SHA-256 `e36e81d58348db6607a374f18a77ae54801eb55b810fba2849cf49c14318126d`, 314 bytes; 3 raw rows → 3 observations → 3 published spots |
| Reviewed by / date | Codex, AI-assisted primary-source review, 2026-09-29; repository approval reviewable on this branch, local DB only |
| Publication status | approved only for pinned station first release; `crossReleaseValidated=false`, `completeness=partial` |

### 京都市 公設喫煙場所（施設情報一覧）

Reviewed 2026-09-30 in the [N2 west/central survey](research/2026-09-30-n2-west-central-municipal-survey.md).
Raw evidence and detailed mapping: `services/data-pipeline/fixtures/kyoto-public-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `kyoto-public-smoking-places` |
| Name / publisher | 京都市等の施設に関する情報（一覧表） / 京都市 (著作権者); rows maintained by 文化市民局くらし安全推進課 |
| Kind | municipal |
| Official source URL | https://www.city.kyoto.lg.jp/bunshi/page/0000027498.html: current-operation cross-check only ("All rights reserved"); no values imported |
| Dataset URL | https://data.city.kyoto.lg.jp/dataset/00003/ |
| Raw data URL | https://data.city.kyoto.lg.jp/resource/?id=21432, a POST form download of `20260903182354_data（令和8年9月3日現在）.csv`; no GET file URL exists |
| License name / applicability | CC BY 4.0, shown on the dataset and on this exact resource (著作権者 京都市); 京都市オープンデータ利用規約（第３版）§1 applies the per-dataset license |
| License URL / original terms | https://creativecommons.org/licenses/by/4.0/legalcode.ja ; https://data.city.kyoto.lg.jp/contents.php?category=0 |
| Redistribution to clients allowed | Yes, CC BY 4.0 §2(a)(1)(A), with attribution |
| Modification/derivation allowed | Yes, CC BY 4.0 §2(a)(1)(B); changes are indicated |
| Share-alike obligations | None |
| Required attribution text | `出典：京都市オープンデータ「京都市等の施設に関する情報（一覧表）」施設情報一覧（令和８年９月３日現在） https://data.city.kyoto.lg.jp/dataset/00003/ 著作権者 京都市 クリエイティブ・コモンズ・ライセンス 表示4.0国際 https://creativecommons.org/licenses/by/4.0/legalcode.ja MannerPathが喫煙場所カテゴリを抽出・正規化して作成。京都市は本データの利用により生じた結果について責任を負いません。` (the portal asks derived works to credit 『京都市オープンデータ』) |
| Geographic scope / completeness | City-run 公設喫煙場所 in 京都市 (category 138). Partial: 17 of 19 category rows; the two 西大路 rows conflict with the official page and are withheld |
| Update cadence | Irregular; the portal has republished the file about quarterly (2025-11-14, 2025-12-22, 2026-01-09, 2026-03-10, 2026-06-18, 2026-09-03). No SLA |
| Observation date available | Yes, dataset-level: the resource is titled 令和８年９月３日現在 → `observedOn = 2026-09-03`. Fetch and upload times are not used |
| Coordinate semantics | Explicit 緯度/経度 decimal points of each named place, identical to the city's own map links for the same IDs. Datum, accuracy, entrance position and derivation method are **unstated**; used under the existing display-lat/lon convention without geocoding |
| Automation suitability | Deterministic bytes, exact header, 53 columns, UTF-8 with BOM. Download is a POST form per resource ID; each release has a new resource ID, so no `refreshTarget` |
| Current operation | The 2025-08-14 official page links 17 selected IDs at identical coordinates. Conflicts: ID 1781 is shown there as 北側改札口前（2階） at the old point (CSV: 南側, moved about 50 m) and ID 2132 is absent, so both are excluded |
| Reviewed release | SHA-256 `bd37bbcbc413751f8ae5e3e5c88b397a452f953aad1b330c326cbaba137715cc`, 843,922 bytes; 1,777 raw rows → 17 observations → 17 published spots |
| Reviewed by / date | Claude Code, AI-assisted primary-source review, 2026-09-30; local DB only |
| Publication status | approved only for the pinned first release; `crossReleaseValidated=false`, `completeness=partial` |

### 小松空港 喫煙場所（公式サイト） — ADR-0018 factReference page-fact source

Reviewed 2026-10-11 under ADR-0018 (D-A, D-R, D-C). Normalized fact sheet, anchor and rights reading:
`services/data-pipeline/fixtures/komatsu-airport-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `komatsu-airport-smoking-places` |
| Name / publisher | 小松空港ホームページ「よくあるお問い合わせ：喫煙場所はどこですか。」 / 小松空港協議会 (official airport site) |
| Kind | operator |
| Official source URL | https://www.komatsuairport.jp/faq/q85.html |
| Rights basis | **factReference** (ADR-0018 §3). No licence. 著作権について reserves the works' expression (無断で複製・転用不可, 著作権法上認められた場合を除き); no clause prohibits information use, data acquisition or databases. Only normalized facts are stored; no text, image, floor map, screenshot or logo. Engineering classification, not legal clearance |
| Redistribution to clients | Normalized facts and an independently sourced anchor only |
| Required attribution text | `出典：小松空港ホームページ「喫煙場所はどこですか。」 …（2026-10-11確認）。位置の目安：国土数値情報（空港データ）（国土交通省）…のターミナルビル位置。MannerPathが事実のみを正規化して作成し、ピンは施設の代表点で喫煙場所そのものの位置ではありません。…` (full text in the adapter) |
| Geographic scope / completeness | The four smoking places the page lists at 小松空港 (小松市). Partial |
| Location | `areaApproximate`, `locationArea.scope = facility`: 国土数値情報 C28 (令和3年度, 商用可, 出典・加工表示) TerminalBuilding `cf04_00071`. The four zones share this one anchor, so they are **one** spot |
| Access | `accessType = unknown`: two of the four zones are after security (搭乗者のみ), so neither `public` nor `facilityOnly` holds for the one spot; the name keeps 「一部は保安検査後」. No per-zone access model |
| Current operation evidence hold | A missing fact range or page (live source health) lets a maintainer hold the spot with `npm run source:hold` (migration 0033); a changed page is re-reviewed, not held |
| Observation date | The page states none. `observedOn = 2026-10-11` is the day the publisher's current page was checked (D-C); not a site visit |
| Current operation | Listed on the current page; source health re-checks the scoped fact text and the copyright notice (review-metadata.json) |
| Reviewed release | Fact sheet SHA-256 `55968506e9e271a197f70a7d8a6ec6e32ddd998840da24c1a31debf6c7463f3f`; 1 record → 1 published spot |
| Reviewed by / date | Claude Code, AI-assisted primary-source review under maintainer decisions D-A/D-R/D-C, 2026-10-11; local DB only |
| Publication status | approved for the pinned fact sheet only; `crossReleaseValidated=false`, `completeness=partial` |

### 中央区 区営指定喫煙場所（公園） — ADR-0018 factReference page-fact source

Reviewed 2026-10-18 under ADR-0018 (D-A, D-R, D-C). Normalized fact sheet, exclusions, anchor and rights reading:
`services/data-pipeline/fixtures/chuo-park-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `chuo-park-smoking-places` |
| Name / publisher | 中央区ホームページ「中央区内指定喫煙場所一覧」区営指定喫煙場所 / 中央区 |
| Kind | municipal |
| Official source URL | https://www.city.chuo.lg.jp/a0030/kenkouiryou/kenkou/tobacco/kitsuenbasho/kitsuenichiran.html |
| Rights basis | **factReference** (ADR-0018 §3). No licence for the page. 「著作権について」 reserves copyright and forbids unauthorized 転載・改変; no clause prohibits information use, data acquisition or databases. Only normalized names, zones, hours and existence are stored; no text, map, PDF, image or logo. Engineering classification, not legal clearance |
| Anchor source | 中央区オープンデータ 区内の公園一覧 (koenichiran.csv), CC BY 4.0 under 中央区オープンデータ利用規約; exact 名称 match, release SHA-256 `4afdc6462d1186f0a24efd2f20cdd0e4620bb57ea0f0f858570f17acc7f66979`. Supplies park points only, never existence. Datum unstated; used under the display lat/lon convention (assumption, as for 江東区) |
| Required attribution text | `出典：中央区ホームページ「中央区内指定喫煙場所一覧」…（2026-10-18確認）。位置の目安：このデータベースは以下の著作物を改変して利用しています。区内の公園一覧、中央区、クリエイティブ・コモンズ・ライセンス 表示 4.0 国際 …` (full text in the adapter) |
| Geographic scope / completeness | 14 of the 21 ward-run places (parks with a park-list point, not suspended). Private designated places excluded. Partial |
| Location | `areaApproximate`, `locationArea.scope = facility`, kind `park`: park representative point, never the smoking place's own point. Two parks with two listed places each (千代橋 東/西, 石川島 中央大橋側/相生橋側) are **one** spot each |
| Hours / access | Page 供用時間: unqualified 0:00-24:00 → all day; ranges with the cleaning qualifier or differing per zone → unparsed. `accessType = public` (ward-run designated place in a public park); tobacco types and environment unknown |
| Observation date | `observedOn = 2026-10-18`, the day the current page was checked (D-C); not a site visit |
| Current operation | Listed without suspension on the current page; source health re-checks the scoped 区営 section and the copyright clause (review-metadata.json). 築地川祝橋公園 (suspension from 2026-10-19) is excluded |
| Reviewed release | Fact sheet SHA-256 `be67c5505848afc9dd1ae4c4194b10a99f04f6363b0f6e43b0c197488be06d9c`; 14 records → 14 published spots |
| Reviewed by / date | Claude Code, AI-assisted primary-source review under maintainer decisions D-A/D-R/D-C, 2026-10-18; local DB only |
| Publication status | approved for the pinned fact sheet only; `crossReleaseValidated=false`, `completeness=partial`; not deployed |

### 中央区 民間指定喫煙場所 — ADR-0018 factReference page-fact source

Reviewed 2026-10-18 (page re-fetched unchanged 2026-10-19 JST) under ADR-0018 (D-A, D-R, D-C). Normalized fact sheet,
exclusions, anchor and rights reading: `services/data-pipeline/fixtures/chuo-private-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `chuo-private-smoking-places` |
| Name / publisher | 中央区ホームページ「中央区内指定喫煙場所一覧」民間指定喫煙場所 / 中央区 |
| Kind | municipal |
| Official source URL | https://www.city.chuo.lg.jp/a0030/kenkouiryou/kenkou/tobacco/kitsuenbasho/kitsuenichiran.html |
| Rights basis | **factReference** (ADR-0018 §3), same page and 「著作権について」 reading as `chuo-park-smoking-places`. Only normalized names, zones, hours, addresses and existence are stored. Engineering classification, not legal clearance |
| Anchor source | `officialAddressGeocode` (address-anchor-gate.v2): the page's 所在地 through abr-geocoder 2.3.1 over ABR release `abr-tokyo-6wards-2026-10-18:sha256:30b45f8a…6ac2` (公共データ利用規約 1.0). Supplies the address's representative point only, never existence |
| Required attribution text | `出典：中央区ホームページ「中央区内指定喫煙場所一覧」…（2026-10-18確認）。位置の目安：アドレス・ベース・レジストリ（デジタル庁）…` (full text in the adapter) |
| Geographic scope / completeness | 58 listed → 50 places kept → 47 spots. Excluded: 5 suspended, paspa小舟町 (紙巻き suspended; held until tobacco types can be stated safely), THE TOBACCO NIHOMBASHI MK-238 (address remainder not split), 晴海客船ターミナル (facility closed 2022-02-20 per 東京都港湾局). Partial |
| Location | `areaApproximate`, `locationArea.scope = facility`: the address's representative point, never the smoking place, entrance or floor. Same-anchor rule: 八重洲地下街 1–3 and GSパーク銀座5丁目 9/15 are one spot each |
| Hours / access | Page 供用時間 verbatim with its 注記; every range is qualified, so all stay unparsed and openNow is never asserted. Access, host, tobacco types, spot type and environment unknown |
| Observation date | `observedOn = 2026-10-18`, the day the current page was checked (D-C); not a site visit |
| Current operation | Listed without suspension on the current page; source health re-checks the whole scoped 民間 section and the copyright clause (review-metadata.json) |
| Reviewed release | Fact sheet SHA-256 `464673d8e558c1bc9f9429fd58b5762d8a123f70fd9eb9285294248056ef1442`; 47 records → 47 published spots |
| Reviewed by / date | Claude Code, AI-assisted primary-source review under maintainer decisions D-A/D-R/D-C, 2026-10-18; local DB only |

### 千代田区 無料喫煙所（公衆喫煙所） — ADR-0018 factReference page-fact source, address-geocode anchors

Reviewed 2026-10-19 under ADR-0018 (D-A item 5, D-R, D-C). Normalized fact sheet, batch triage, exclusions, anchor and
rights reading: `services/data-pipeline/fixtures/chiyoda-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `chiyoda-smoking-places` |
| Name / publisher | 千代田区ホームページ「無料喫煙所（公衆喫煙所）のご案内」 / 千代田区 |
| Kind | municipal |
| Official source URL | https://www.city.chiyoda.lg.jp/koho/machizukuri/sekatsu/jore/muryokitsuenjo.html |
| Rights basis | **factReference** (ADR-0018 §3). 千代田区ホームページ利用規約 allows copying and adaptation, commercial use included, with a source credit and an edited/processed statement; photos/illustrations excluded; the SMOKING AREA MAP images are excluded by the ward and not used. Only normalized names, hours, existence and the page's address lots are stored. Engineering classification, not legal clearance |
| Anchor source | ABR representative point of each row's own address (abr-geocoder 2.3.1, pinned release `ADDRESS_ANCHOR_DATASET_RELEASE`, gate `address-anchor-gate.v2`, `residential_detail` only in this release). Supplies points only, never existence. No SRID stated; approximate pin only |
| Required attribution text | `出典：千代田区ホームページ「無料喫煙所（公衆喫煙所）のご案内」（…）を加工して作成（2026-10-19確認）。位置の目安：アドレス・ベース・レジストリ（デジタル庁、公共データ利用規約 第1.0版）の住所代表点…` (full text in the adapter) |
| Geographic scope / completeness | 30 spots from 31 of the 78 listed places (bulk-intake adoptable rows). 47 excluded: one suspended, one mobile trailer, 9 without a single lot or with an area remainder, 38 whose lot ABR resolves only at parcel/町字 level or with an unmatched remainder. Partial |
| Location | `areaApproximate`, `locationArea.scope = facility`, kind `facility`: an address point, never the smoking room's own point. 三久ビル喫煙所 and paspa霞が関 share one address and are **one** spot |
| Hours / access | Page 開放時間 kept verbatim and always unparsed. `accessType = public`, `spotType = publicSmokingRoom`, `environment = indoor` (the page's 助成施設 definition); tobacco types and host type unknown |
| Observation date | `observedOn = 2026-10-19`, the day the current page was checked (D-C); not a site visit |
| Current operation | Listed without suspension on the current page; source health re-checks the whole scoped list with the 助成施設 definition and the 利用規約 (review-metadata.json) |
| Reviewed release | Fact sheet SHA-256 `535f8940d3551c3a218c4c8c500ad28bfe30a6536b074e5b6b10c595994a5d61`; 30 records → 30 published spots |
| Reviewed by / date | Claude Code, AI-assisted primary-source review under maintainer decisions D-A/D-R/D-C, 2026-10-19; local DB only |
| Publication status | approved for the pinned fact sheet only; `crossReleaseValidated=false`, `completeness=partial`; not deployed |

### 渋谷区 区内公共喫煙所一覧 — ADR-0018 factReference page-fact source, address-geocode anchors

Reviewed 2026-10-19 under ADR-0018 (D-A item 5, D-R, D-C). Normalized fact sheet, batch triage, exclusions, anchor and
rights reading: `services/data-pipeline/fixtures/shibuya-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `shibuya-smoking-places` |
| Name / publisher | 渋谷区ポータル「区内公共喫煙所一覧」 / 渋谷区 |
| Kind | municipal |
| Official source URL | https://www.city.shibuya.tokyo.jp/kankyo/machi-seiso/kitsuen/smokingplace.html |
| Rights basis | **factReference** (ADR-0018 §3). サイトポリシー「著作権について」 reserves copyright and forbids 転載・複製; no clause prohibits information use, data acquisition or databases. Only normalized names, floors, hours, addresses and existence are stored. Engineering classification, not legal clearance |
| Anchor source | ABR representative point of each row's own address (abr-geocoder 2.3.1, pinned release `ADDRESS_ANCHOR_DATASET_RELEASE`, gate `address-anchor-gate.v2`, all `residential_detail`). Supplies points only, never existence. No SRID stated; approximate pin only |
| Required attribution text | `出典：渋谷区ポータル「区内公共喫煙所一覧」（…）（2026-10-19確認）。MannerPathが事実のみを正規化して作成。位置の目安：アドレス・ベース・レジストリ（デジタル庁、公共データ利用規約 第1.0版）の住所代表点…` (full text in the adapter) |
| Geographic scope / completeness | 45 listed → 31 places → 30 spots. Not published: 8 区設置 frontages (「…先」), 表参道第二～第十, 代々木公園 A地区, Shibuya Sakura Stage (「1-1他」), 2 lots ABR does not fully match, and Ploom LOUNGE 渋谷 (tobacco-maker brand lounge, excluded under the no-brand-promotion rule). Partial |
| Location | `areaApproximate`, `locationArea.scope = facility`, kind `facility`: an address point, never the smoking place, entrance or floor. THE TOBACCO SHIBUYA SECOND and 渋谷パルコ 1階 share 宇田川町15-1 and are **one** spot |
| Hours / access | Page hours and （注） verbatim, always unparsed. `accessType = public`; `hostType = municipality` only for 区設置喫煙所; spot type, environment and tobacco types unknown (type notes stay visible in the hours text) |
| Observation date | `observedOn = 2026-10-19`, the day the current page was checked (D-C); not a site visit |
| Current operation | Listed without suspension on the current page; source health re-checks the whole list and the copyright clause (review-metadata.json) |
| Reviewed release | Fact sheet SHA-256 `68e26b09a7928b16264c178441b6a5bd40af7ac94fd1f8031beadfd5be03dbef`; 30 records → 30 published spots |
| Reviewed by / date | Claude Code, AI-assisted primary-source review under maintainer decisions D-A/D-R/D-C, 2026-10-19; local DB only |
| Publication status | approved for the pinned fact sheet only; `crossReleaseValidated=false`, `completeness=partial`; not deployed |

### 豊島区 区指定喫煙所 — ADR-0018 factReference page-fact source, address-geocode anchors

Reviewed 2026-10-19 under ADR-0018 (D-A item 5, D-R, D-C). Normalized fact sheet, batch triage, exclusions, anchor and
rights reading: `services/data-pipeline/fixtures/toshima-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `toshima-smoking-places` |
| Name / publisher | 豊島区ホームページ「区指定喫煙所」 / 豊島区 |
| Kind | municipal |
| Official source URL | https://www.city.toshima.lg.jp/152/machizukuri/sumai/bika/taisaku/025701.html |
| Rights basis | **factReference** (ADR-0018 §3). サイトポリシー「著作権について」: 無断で複製・転用不可 (expression); no clause prohibits information use, data acquisition or databases. Only normalized names, hours, addresses and existence are stored. Engineering classification, not legal clearance |
| Anchor source | ABR representative point of each row's own address (abr-geocoder 2.3.1, pinned release `ADDRESS_ANCHOR_DATASET_RELEASE`, gate `address-anchor-gate.v2`, all `residential_detail`). Supplies points only, never existence. No SRID stated; approximate pin only |
| Required attribution text | `出典：豊島区ホームページ「区指定喫煙所」（…）（2026-10-19確認）。MannerPathが事実のみを正規化して作成。位置の目安：アドレス・ベース・レジストリ（デジタル庁、公共データ利用規約 第1.0版）の住所代表点…` (full text in the adapter) |
| Geographic scope / completeness | 7 listed → 4 spots. Not published: 池袋駅東口・北口 (区営, frontage 「…番先」 only) and サンカクスクエア (休止). Partial |
| Location | `areaApproximate`, `locationArea.scope = facility`, kind `facility`: an address point, never the smoking place, entrance or floor |
| Hours / access | Page 時間 verbatim, always unparsed. `accessType = public`; `hostType = municipality` only for the 区営 place; spot type, environment and tobacco types unknown |
| Observation date | `observedOn = 2026-10-19`, the day the current page was checked (D-C); not a site visit |
| Current operation | Listed without suspension on the current page; source health re-checks the whole list, including the suspended row, and the copyright clause (review-metadata.json) |
| Reviewed release | Fact sheet SHA-256 `feb1e8201a0839a3f24d61769da8fc5968aeca3c62062ec6a761fac901ddc31c`; 4 records → 4 published spots |
| Reviewed by / date | Claude Code, AI-assisted primary-source review under maintainer decisions D-A/D-R/D-C, 2026-10-19; local DB only |
| Publication status | approved for the pinned fact sheet only; `crossReleaseValidated=false`, `completeness=partial`; not deployed |

### 江東区 公共喫煙所一覧（公園） — blocked candidate

Same package's raw https://www.opendata.metro.tokyo.lg.jp/koto/131083_237_public_smoking_area_park.csv
has clear CC BY 4.0 applicability but a current-operation conflict: the
[official park prohibition](https://www.city.koto.lg.jp/470601/machizukuri/kasenkoen/sebi/jidouyuenkinen.html)
states all ward parks became smoke-free on 2022-01-01. No applicable exception was established.
Publication status: **blocked**; no adapter, ingest or canonical values. Do not equate a later
catalog timestamp with current smoking permission. Remaining surveyed candidates with unresolved
license/raw coordinates are also blocked, with per-ward reasons in the survey linked above.

### 武蔵野市 公衆喫煙所（地域生活環境指標）

Approved pinned first release, Codex primary-source review 2026-09-30, Issue #113.
The complete approval gate, exact resource-level license applicability, retrieval hashes,
current-operation check and field semantics are in
[PROVENANCE.md](../services/data-pipeline/fixtures/musashino-public-smoking-areas/PROVENANCE.md).

| Field | Value |
|---|---|
| Source ID / publisher | `musashino-public-smoking-areas` / 武蔵野市 |
| Dataset | [4(2)トイレおよび路上禁煙エリア・公衆喫煙所 令和4年版地域生活環境指標](https://www.city.musashino.lg.jp/shiseijoho/tokeishiryo/chiikiseikatsu_kankyoshihyo/1040384/1040390.html) |
| Raw resource | https://www.city.musashino.lg.jp/_res/common/opendata_kikaku/toilet.zip ; exact KML/KMZ member, not projected CSV |
| License | Exact item explicitly CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ ; sharing/adaptation allowed with attribution/change notices, no share-alike |
| Attribution | `出典：武蔵野市「4(2)トイレおよび路上禁煙エリア・公衆喫煙所 令和4年版地域生活環境指標」 https://www.city.musashino.lg.jp/shiseijoho/tokeishiryo/chiikiseikatsu_kankyoshihyo/1040384/1040390.html 元データ https://www.city.musashino.lg.jp/_res/common/opendata_kikaku/toilet.zip CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ MannerPathが公衆喫煙所のKML Pointを抽出・正規化して作成。武蔵野市による推奨・保証を意味しません。` |
| Reviewed hash / count | KML SHA-256 `fc6986b986ec315691299a12583f14a8fd942e34075fd1e9e44837dc72c57a7c`; 25 raw Placemarks → 3 exact public-smoking Points → 3 published spots |
| Scope | 吉祥寺・三鷹・武蔵境 station sites; `partial`. Toilets and prohibited-area polygons excluded. Newer fourth official site lacks coordinates in this fixture and is excluded |
| Coordinate semantics | Publisher-supplied WGS1984 KML smoking-site Points; positional/entrance accuracy unstated; no geocoding |
| Dates / cadence | Exact observation date unstated: `observedOn`/`lastVerifiedAt` NULL. Annual edition, no update SLA. Fetch/HTTP/page dates retained separately |
| Publication / refresh | First reviewed SHA/URL/NULL date only; `crossReleaseValidated=false`; no refresh target |

No canonical attributes come from the ordinary current-operation page. Field uncertainty and
excluded categories are enforced in the dedicated pinned reader; existing SourceAdapter contracts
and schema remain unchanged.

### 港区 指定喫煙場所（施設情報）

Targeted [batch 2 review](research/2026-09-30-tokyo-n1-source-batch-2.md), Issue #109.
Immutable fixture, publisher metadata and exact mapping: `services/data-pipeline/fixtures/minato-designated-smoking-areas/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `minato-designated-smoking-areas` |
| Name / publisher | 港区 指定喫煙場所（施設情報） / 港区; catalog author 企画経営部区長室 |
| Kind | municipal |
| Original dataset URL | https://opendata.city.minato.tokyo.jp/dataset/minatokushisetsujoho_fukugo — 複合施設・男女平等参画施設・その他の施設 |
| Raw resource URL | https://opendata.city.minato.tokyo.jp/dataset/c02688a0-2e85-4637-aa36-edb37b3d010b/resource/02705cbf-d01a-4f32-98c1-05329a11d316/download/minatokushisetsujoho_fukugo.csv |
| License / exact applicability | CC BY 4.0, permitted by original same-host catalog terms https://opendata.city.minato.tokyo.jp/about . Exact resource is hosted catalog content, not an external-site link. https://opendata.city.minato.tokyo.jp/pages/exhibit excludes only ちぃばすGTFS and 赤ちゃんの駅; not this resource. Ordinary website/map content is not approved as a value source |
| License URL / original terms | https://creativecommons.org/licenses/by/4.0/ ; https://creativecommons.org/licenses/by/4.0/legalcode.ja ; https://opendata.city.minato.tokyo.jp/about |
| Redistribution to clients allowed | Yes: catalog terms allow copying/public transmission/commercial use; CC BY §2(a)(1) |
| Modification/derivation allowed | Yes: catalog terms allow adaptation; credit source/use date and disclose extraction/normalization, no false publisher authorship; CC BY §2/§3 |
| Share-alike obligations | None; preserve attribution/notices and avoid conflicting downstream restrictions |
| Required attribution text | `出典：港区オープンデータカタログサイト「複合施設・男女平等参画施設・その他の施設」 https://opendata.city.minato.tokyo.jp/dataset/minatokushisetsujoho_fukugo 元データ https://opendata.city.minato.tokyo.jp/dataset/c02688a0-2e85-4637-aa36-edb37b3d010b/resource/02705cbf-d01a-4f32-98c1-05329a11d316/download/minatokushisetsujoho_fukugo.csv （2026年9月30日に利用） CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ MannerPathが指定喫煙場所を抽出・正規化して作成。` |
| Geographic scope / completeness | Partial 港区 designated smoking points: exact classification `009013004000`, `第2分類=指定喫煙場所`, publisher smoking-facility URL; exclude 109.html. 169 raw records, 115 smoking-classified, 114 published; 54 other facilities and one uncertain point raw-only. Not a claim of all 116 current aggregate sites |
| Current operation evidence | https://www.city.minato.tokyo.jp/kankyouseisaku/shiteikitsuenbasyo.html (updated 2026-07-10, list as of 2026-06-01) and 115 publisher smoking facility pages reviewed 2026-09-30. Included names correspond to current aggregate; 109 omitted there, closure unknown, excluded conservatively. No HTML value import |
| Coordinates | Explicit decimal 緯度/経度 for smoking locations, corroborated by publisher GeoJSON Point features. CRS/accuracy/entrance semantics undeclared; supplied display points only. No geocoding/map-vendor supplementation. Co-located floors preserve separate publisher identities |
| Observation date | none; `observedOn` and `lastVerifiedAt` NULL. 最終更新日 is page modification, not observation |
| Update frequency | Unspecified; official catalog describes automatic CSV conversion but no guaranteed interval/SLA. Resource modified 2026-07-16, export trailer Ver20260714, not observation time |
| Stable automated fetch | Unauthenticated GET, stable named official raw URL; immutable pinned release only, no `refreshTarget` |
| Reviewed release / policy | SHA-256 `d11ad6a5c2c72bba114d58bc7cce9f84f54338c75ee37cdd275b7680c6314220`, 96,869 bytes, exact URL/NULL date/114 observations; `crossReleaseValidated=false`, `completeness=partial`. Any changed content needs another review |
| Uncertain fields | Hours retained unparsed where supplied; no openNow inference. Tobacco support, physical type, access, fee, host and other unsupported fields unknown; address raw-only |
| Reviewed by / date | Codex, AI-assisted primary-source review, 2026-09-30, Issue #109; repository approval reviewable in this branch |
| Publication status | approved for pinned first release and exact scoped extraction only |

### 鹿児島市 路上禁煙区マナー灰皿 — blocked candidate

Surveyed 2026-09-30 in the [N2 west/central survey](research/2026-09-30-n2-west-central-municipal-survey.md).
The raw CSV https://data.bodik.jp/dataset/e7b3a67c-b67d-41ad-9808-6f9a11696c85/resource/947f79ad-91c7-4b4d-bace-744eac2b726f/download/3-15_haizara.csv
(4 rows) has clear CC BY 4.0 applicability through the city's BODIK catalog terms and explicit
経度/緯度, but conflicts with current official evidence. The city states that the 路上禁煙地区
prohibits all smoking, including portable-ashtray use, with no exception for these ashtrays. Three
of the four points fall inside the publisher's own zone polygons. An ashtray's existence does not
establish smoking permission. Publication status: **blocked**, with no adapter, ingest or canonical
values, until the publisher states what the ashtrays are for.

### 仙台市 海岸公園（井土地区）内の喫煙所 — repository onboarding, not production rollout

Fixture/provenance: `services/data-pipeline/fixtures/sendai-kaigan-park-smoking-areas/`. Review scope is one explicitly evidenced park-level approximate result, not the entire public-facility dataset or individual exact smoking points.

| Field | Value |
| --- | --- |
| Source ID | `sendai-kaigan-park-smoking-areas` |
| Name / Kind | 仙台市 海岸公園（井土地区）内の喫煙所 / municipal |
| Dataset URL | https://www.city.sendai.jp/joho-kikaku/shise/security/kokai/opendata_example.html ; exact-resource license result at https://www.city.sendai.jp/opendata/index.php (search 公共施設一覧) |
| Original release URL | https://www.city.sendai.jp/joho-kikaku/shise/security/kokai/documents/041009_public_facility.csv |
| License name | クリエイティブ・コモンズ表示4.0国際ライセンス (CC BY 4.0), exact-resource official catalog label |
| Original terms / License URL | https://www.city.sendai.jp/joho-kikaku/shise/security/kokai/opendata.html ; https://creativecommons.org/licenses/by/4.0/legalcode.ja |
| Required attribution text | `出典：仙台市オープンデータ「公共施設一覧」 https://www.city.sendai.jp/joho-kikaku/shise/security/kokai/documents/041009_public_facility.csv CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ MannerPathが喫煙所の記載を抽出・正規化して作成。ピンは海岸公園（井土地区）の目安であり、喫煙所の正確な位置ではありません。` |
| Redistribution to clients allowed | yes, CC BY 4.0 §2(a)(1), subject to attribution and notice retention under §3; source disclaimers retained in provenance |
| Modification/derivation allowed | yes, CC BY 4.0 §2(a)(1); extraction/normalization and approximate treatment disclosed; no endorsement implied |
| Share-alike obligations | none under CC BY 4.0 |
| Observation date available | none established for smoking amenity; `observedOn=null`, `lastVerifiedAt=null`. April 1, 2026 dataset baseline and May 13 publication are separate metadata |
| Existence / current-operation review | exact row `000000001388` explicitly states smoking amenity. Its linked designated-operator homepage https://bouken-asobiba-net.com/bouhiro/ currently identifies smoking areas and carries an October 8, 2026 notice; no closure/prohibition found in inspected homepage body. No onsite verification claimed; operator values are not imported |
| Coordinate authority | same-row park representative `名称` / `緯度` / `経度`, reviewed under ADR-0017; release-digest/row-bound anchor checked against immutable evidence before resolve; always `areaApproximate`, never `publisherPoint` |
| Unsupported values | smoking hours, open-now, tobacco type, environment and access remain unknown. Park hours and operator facility hours are not smoking hours |
| Completeness / refresh | partial, one park-level result; pinned first release only, no automatic refresh or approved cross-release matching |
| Reviewed by / date | Codex, 2026-10-11, primary publisher terms, CC legal code, exact-resource catalog, current operator and same-row anchor review; repository onboarding explicitly authorized by maintainer in this task |
| Publication status | approved in this repository onboarding scope. **Production rollout not performed or authorized by this entry**; existing six-source production corpus remains unchanged |

The operator diagram's two smoking places do not create two invented records. Full original CSV bytes stay immutable evidence, with only the reviewed row contributing one approximate observation. Linked images, operator pages, station-east smoking areas and unrelated facility rows inherit no permission or source approval from this entry.

## Nationwide airport fact-reference batch — 2026-10-14

Approved only for the pinned normalized fact-sheet releases below (ADR-0018 D-A/D-R/D-C), reviewed by Codex source-review. These are operator existence sources, not open-licensed webpage datasets. No HTML, images, maps, logos or expressive prose is distributed. Public attribution links the operator homepage; precise page URLs are internal verification references. Every facility has one `areaApproximate` spot, `locationArea.scope=facility`, access unknown/null detail and unknown smoking hours, tobacco support and environment. No facility hours are imported. Freshness is listed-as-of the check, not a site visit.

| Source ID | Facility / jurisdiction | Existence / terms review | Terminal feature | Pinned facts |
|---|---|---|---|---|
| `hiroshima-airport-smoking-places` | 広島空港 / 広島県・三原市 | https://www.hij.airport.jp/news/2025/02/terminalinfo-smokingarea.html / https://www.hij.airport.jp/about/index.html — about/index.html §1; homepage links §2 | `cf04_00079` | [3 zones → 1 spot](../services/data-pipeline/fixtures/hiroshima-airport-smoking-places/PROVENANCE.md) |
| `kochi-airport-smoking-places` | 高知龍馬空港 / 高知県・南国市 | https://www.kochiap.co.jp/faq/ / https://www.kochiap.co.jp/privacy/ — privacy/footer; smoking FAQ footer | `cf04_00052` | [2 zones → 1 spot](../services/data-pipeline/fixtures/kochi-airport-smoking-places/PROVENANCE.md) |
| `matsuyama-airport-smoking-places` | 松山空港 / 愛媛県・松山市 | https://www.matsuyama-airport.co.jp/service/smoking.html / https://www.matsuyama-airport.co.jp/links.html — links.html: リンクについて | `cf04_00053` | [5 zones → 1 spot](../services/data-pipeline/fixtures/matsuyama-airport-smoking-places/PROVENANCE.md) |
| `miyazaki-airport-smoking-places` | 宮崎ブーゲンビリア空港 / 宮崎県・宮崎市 | https://www.miyazaki-airport.co.jp/faq / https://www.miyazaki-airport.co.jp/use — use: 著作権について; リンクについて | `cf04_00050` | [2 zones → 1 spot](../services/data-pipeline/fixtures/miyazaki-airport-smoking-places/PROVENANCE.md) |
| `oita-airport-smoking-places` | 大分空港 / 大分県・国東市 | https://www.oita-airport.jp/qa/ / https://www.oita-airport.jp/sitepolicy/ — sitepolicy: 著作権について | `cf04_00096` | [2 zones → 1 spot](../services/data-pipeline/fixtures/oita-airport-smoking-places/PROVENANCE.md) |
| `takamatsu-airport-smoking-places` | 高松空港 / 香川県・高松市 | https://www.takamatsu-airport.com/guide/s013/ / https://www.takamatsu-airport.com/policy/ — policy: ホームページの著作権について | `cf04_00054` | [3 zones → 1 spot](../services/data-pipeline/fixtures/takamatsu-airport-smoking-places/PROVENANCE.md) |
| `yonago-airport-smoking-places` | 米子鬼太郎空港 / 鳥取県・境港市 | https://www.yonago-air.com/faq / https://www.yonago-air.com/siteinfo/ — siteinfo: 著作権について §2 | `cf04_00077` | [2 zones → 1 spot](../services/data-pipeline/fixtures/yonago-airport-smoking-places/PROVENANCE.md) |

Rights classification: reviewed clauses reserve copyright/reproduction of expression (R1); they do not grant raw-file redistribution (R2). No explicit information-use/database/service-use prohibition (R3/R4) was found in the reviewed scope. Homepage-only link conditions are honored without copying banners. Each source carries `rightsBasis=factReference`, null license fields, source-specific terms URLs/reading/date and government anchor attribution. This is an engineering reading under maintainer D-R, not legal clearance.

Anchor source: 国土交通省 国土数値情報 空港データ C28 令和3年度, [catalog](https://nlftp.mlit.go.jp/ksj/gml/datalist/KsjTmplt-C28-v3_0.html), [original terms](https://nlftp.mlit.go.jp/ksj/other/agreement_02.html). Commercial use is permitted with attribution, accuracy caveats and processing notice. C28-21_GML.zip SHA-256 `07d69353a34558d7ebd21d4b5f62b685d4f9b9d0e55c6eed6ce05aefcc6b7b35`; UTF-8/C28-21.xml SHA-256 `3fdbef2b7bd514a3aa22235d9874c508d56597a0407e7b4e1f1815e36ac7a158`. Each Airport → TerminalBuilding → point identity was checked against the official feature and administrative code. Points represent passenger terminals, never smoking zones. This dataset supplies no existence evidence.

Completeness is partial and `crossReleaseValidated=false`; no automatic refresh is approved. Changed bytes, smoking-page scope loss, closure/relocation conflicts, publisher objection, rights prohibition or mismatched anchor identity require review/hold via the existing gate. Takamatsu excludes the closed international boarding room; Oita excludes the former cash-corner location; Hiroshima excludes the closed domestic-arrival exterior. Repository review does not deploy a source: the deployed production inventory remains six sources / 513 published; health defaults remain unchanged.

Kagoshima Airport is **not approved** in this batch: its terms reject commercial-purpose linking. No adapter, fixture or spot is added for it. See [batch review](research/2026-10-14-nationwide-airport-expansion.md) and machine-readable evidence.

### 金沢市：割鮮のむら・金沢市民芸術村 — independent operator factReference sources

Reviewed 2026-11-07 under ADR-0018 D-A/D-R/D-C. Each is a separate first-party operator source and a single pinned normalized fact sheet; neither is a municipal dataset or a third-party map import.

| Field | 割鮮のむら | 金沢市民芸術村 |
|---|---|---|
| Source ID | `kassen-nomura-smoking-places` | `kanazawa-artvillage-smoking-places` |
| Official page | https://www.kassen-nomura.com/about/ | https://www.artvillage.gr.jp/facilities/square |
| Smoking existence | Store-exterior smoking space; interior smoke-free | Smoking place along 大和町広場 garden path |
| Kind / rights | operator / factReference | operator / factReference |
| Location | Official address ABR residential_detail representative point; facility-scope areaApproximate | Official address ABR residential_detail representative point; facility-scope areaApproximate |
| Hours / tobacco / access | unknown; host hours not transferred; non-customer access not claimed | unknown; grounds/gate hours not transferred; general access not claimed |
| Publication status | approved for pinned fact sheet only, local pipeline | approved for pinned fact sheet only, local pipeline |

The reviewed official pages and homepages reserve copyright in their footers; their navigation/footer and scoped search disclosed no separate website terms link or explicit information-use/data-acquisition/database prohibition. D-R permits normalized factual reference, **not an open licence or legal clearance**. No prose, image, map or logo is redistributed. The foundation's event-data CC BY licence is not used for the arts-village facility page. A publisher objection or contradictory restriction requires withdrawal/review.

Location rights are independent: アドレス・ベース・レジストリ（デジタル庁、公共データ利用規約1.0）, actual abr-geocoder2.3.1 run with the unchanged address-anchor gate; no Google/Apple/OSM coordinate. The pin is the facility address's representative point, never the smoking place. Current operation is an undated official-page check on 2026-11-07, not a site visit; smoking facts and copyright scopes have repository-only source-health targets. No production inventory, DB, tile or Worker deployment is expanded.

Full receipts, rights limitations, anchor references and pinned hashes:
`services/data-pipeline/fixtures/kassen-nomura-smoking-places/PROVENANCE.md` and
`services/data-pipeline/fixtures/kanazawa-artvillage-smoking-places/PROVENANCE.md`.

### KKRホテル金沢 — ADR-0018 operator factReference source

Reviewed 2026-11-08 JST. Receipts, rights scope and reproduced address anchor:
`services/data-pipeline/fixtures/kkr-kanazawa-smoking-places/PROVENANCE.md`.

| Field | Value |
|---|---|
| Source ID | `kkr-kanazawa-smoking-places` |
| Publisher / kind | 国家公務員共済組合連合会・KKRホテル金沢 / operator |
| Official smoking-place page | https://kanazawa.kkr.or.jp/facilities/ |
| Existence | 1階ロビー入口側・3階エレベーター側; explicit current smoking-place statement, not merely a hotel POI |
| Rights | factReference, no licence claimed; normalized facts only, no expressive content reproduced |
| Rights context | Hotel copyright footer and privacy policy reviewed. Parent https://www.kkr.or.jp/siteriyo.html introduction excludes other linked sites and §3 requires prior contact for commercial reproduction. Both are recorded; neither parent permission nor legally certain non-applicability is asserted. D-R fact reference is the internal decision; objections/additional information-use restrictions require hold/re-review |
| Location | Official-address ABR residential_detail representative point; areaApproximate / facility; one spot for the two floors, never the smoking-place coordinate |
| Access / tobacco / smoking hours / physical classification | unknown; facility/check-in hours and photos not transferred |
| Current operation | Current official page checked 2026-11-08 JST, not a site visit; source-health smoking/address scopes plus hotel and parent rights context monitored in repository-only inventory |
| Attribution | Operator/source URL/check date plus アドレス・ベース・レジストリ（デジタル庁、公共データ利用規約1.0）, normalization/geocoding notice and facility-point disclaimer; full text in adapter |
| Pinned release | CSV SHA-256 `dee2776a66e4e6c018684c7213b85366919377126482e999d49ba24ed23d65c8`; 1 row → 1 local published spot |
| Status | approved for pinned local-pipeline release only; partial, crossReleaseValidated=false. No production inventory expansion, DB/tile write or deployment |

### 金沢市のホテル4施設 — ADR-0018 operator factReference sources (shared reviewed-facility adapter)

Reviewed 2026-11-08 JST. Receipts, rights scope and reproduced address anchors: each `services/data-pipeline/fixtures/<source>/PROVENANCE.md`. Held, not added: ホテル日航金沢 and 三井ガーデンホテル金沢 (ABR residential_block, gate `unmatchedRemainder`); ダイワロイネットホテル金沢駅西口・MIYABI (site terms Art.11 restrict use beyond private use; operator permission needed).

| Source ID | Facility / publisher | Official page | Existence (normalized) | Address anchor | Rights context | Pinned CSV SHA-256 |
|---|---|---|---|---|---|---|
| `manten-kanazawa-ekimae-smoking-places` | 金沢マンテンホテル駅前 / マンテンホテル株式会社 | https://www.manten-hotel.com/kanazawa/faq/ | 1F駐車場入口横の喫煙室のみ（4F/7Fは客室階のため2026-12-20に掲載対象から除外） | 金沢市北安江1-6-1, ABR residential_detail, areaApproximate / facility | Footer copyright and linked privacy policy reviewed; no information-use or database prohibition found | `cc18762530e5edb60bbb62871647fccf8cca5177612854420d39fe3961d8cf46` |
| `hotel-sanraku-kanazawa-smoking-places` | 金沢白鳥路 ホテル山楽 / Ken Hotels & Resorts Holdings | https://sanraku.kenhotels.com/hakuchoro/faq/ | ロビーエントランス付近の屋外・地下駐車場の喫煙スペース（館内は全館禁煙、喫煙室ではない） | 金沢市丸の内6-3, ABR residential_detail, areaApproximate / facility | Footer rights notice and group privacy policy reviewed; no information-use or database prohibition found | `5a86fa29639fa2968de9ba92b3773bbf2acf7d9bd150b254b8bab8dea0f54384` |
| `route-inn-kanazawa-ekimae-smoking-places` | ホテルルートイン金沢駅前 / ルートインジャパン株式会社 | https://www.route-inn.co.jp/hotel_list/ishikawa/index_hotel_id_231/facilitiesetc/ | 1Fの喫煙スペース（加熱式たばこ専用客室は対象外） | 金沢市昭和町22番5号, ABR residential_detail, areaApproximate / facility | Footer copyright; member terms govern member services (no public-page fact-reference prohibition) | `4c3b9f32a145371b2bd45a38d9a0ccfba3ad05609886a264d02c60f1ac29035f` |
| `hotel-vista-kanazawa-smoking-places` | ホテルビスタ金沢 / 株式会社ビスタホテルマネジメント | https://kanazawa.hotel-vista.jp/ja/facilities | 2Fの喫煙ブース（それ以外の館内は禁煙） | 金沢市広岡2-13-27, ABR residential_detail, areaApproximate / facility | Terms read in full 2026-11-08: reservation-system terms (Art.1 scope, Art.3 for-profit use of the system), accommodation terms, usage rules; no copyright/reproduction/database clause. Reference limited to the public facilities page, never the reservation system | `88156dd6147a2c917584a746609d4e8285e3c6287a9fc8253f4250252c00c6a6` |

Common to all four: factReference, no licence claimed, normalized facts only; one spot per facility, never the smoking-place coordinate; access (incl. non-guest), tobacco types, smoking hours and physical classification unknown; current official page checked 2026-11-08, not a site visit; repository-only source-health scopes for smoking/address facts and rights pages; approved for pinned local-pipeline release only, partial, crossReleaseValidated=false. No production inventory expansion, DB/tile write or deployment.

### 金沢市のホテル 第2バッチ — ADR-0018 operator factReference sources (shared reviewed-facility adapter)

Reviewed 2026-11-08 JST; research in `docs/research/2026-11-08-kanazawa-hotels-batch2.md`. Held, not added: 金沢東急ホテル and the three ホテルマイステイズ (site terms prohibit using content without permission), 野乃金沢 (address gate), チサン バジェット (no official address in page text), インターゲート (sign-design evidence only), スマイルプレミアム東口 (ashtray outside, management unclear).

| Source ID | Facility / publisher | Official page | Existence (normalized) | Address anchor | Rights context | Pinned CSV SHA-256 |
|---|---|---|---|---|---|---|
| `dormy-inn-kanazawa-smoking-places` | 天然温泉 加賀の湧泉 ドーミーイン金沢 / 株式会社共立メンテナンス | https://dormy-hotels.com/dormyinn/hotels/kanazawa/rooms/ | 1Fの液晶TV付喫煙ブース（7Fの喫煙フロアーは客室で対象外） | 金沢市堀川新町2-25（アクセスページ。県名は既存の補完規則）, ABR residential_detail, areaApproximate / facility | Footer rights notice; terms clause 12 (copyrighted works → private use) and clause 11 (commercial acts through the service) recorded as context; no fact-reference/information-use prohibition | `9703a8b70e8b84d955af6cb01f64a13f54a1ce40908f46011cabbcaac0bca864` |
| `smile-hotel-kanazawa-nishiguchi-smoking-places` | スマイルホテル金沢西口駅前 / ホスピタリティパートナーズグループ | https://smile-hotels.com/hotels/kanazawanishiguchiekimae/ | 指定の喫煙スペース（場所・階は記載なし） | 石川県金沢市広岡3丁目2番37号, ABR residential_detail, areaApproximate / facility | Footer copyright; facility privacy/特商法 page governs personal data only; no use restriction found | `0f3e4ab9eac6ac41dca97482a7c01a768addcaa2dd4269926d58a9cd2f8d0b0d` |
| `kanazawa21-museum-smoking-places` | 金沢21世紀美術館 | https://www.kanazawa21.jp/data_list.php?g=35&d=1 | 館内全面禁煙、館外の広坂口付近に喫煙コーナー（正確な位置・時間は記載なし） | 石川県金沢市広坂1-2-1, ABR residential_detail, areaApproximate / facility | Footer copyright; menu サイトポリシー is the personal-information regulation; no use restriction found. Not promoted (no G5) | `5e51ca34698d860c8a3ab0d4a6fb8a100b43f45f73fc88b36b828f828c6064f2` |

Common: factReference, no licence claimed, normalized facts only; one spot per facility, never the smoking-place coordinate; access (incl. non-guest), tobacco types, smoking hours and physical classification unknown; current official page checked 2026-11-08, not a site visit; repository-only source-health scopes; approved for pinned local-pipeline release only, partial, crossReleaseValidated=false. No production inventory expansion, DB/tile write or deployment.
