# 金沢21世紀美術館 — reviewed normalized page facts (ADR-0018)

`kanazawa21-museum-page-facts.csv` is MannerPath's **normalized fact sheet**, not an operator dataset. No HTML, expressive prose, photographs, floor plans, maps, screenshots or logos are redistributed. One facility is one approximate spot.

## Official existence and current operation

- First-party source: [金沢21世紀美術館・入館時のお願い](https://www.kanazawa21.jp/data_list.php?g=35&d=1) (来館のご案内).
- Actual HTTP 200 fetch at `2026-12-20T10:12:21Z`. Sizes and whole-page SHA-256 are in `fetch-receipts.json`; they are receipts, not licences. The raw HTML stays outside the repository.
- Normalized existence fact: under 「館内」 the page states that the whole building is no-smoking and that smoking is at the 喫煙コーナー near 広坂口, outside the museum.
  - The facility's existence alone is not the evidence; the explicit smoking-corner statement is.
- Current-operation check: 2026-12-20 (UTC date of the fetch).
  - The page is current but undated (ADR-0018 D-C).
  - This is a desk check, not a site visit.
- Unknown, and kept unknown:
  - the corner's exact position;
  - its hours (museum hours are never smoking hours);
  - paper/heated tobacco support;
  - general-public conditions;
  - the environment field. 「館外」 is recorded in `zones` and is not mapped to a classification.

## Rights decision — normalized facts only

This is an engineering `factReference` classification under ADR-0018 D-R. It is **not legal clearance, an open licence or operator permission**. The registry licence name and URL remain null.

- The footer reads 「Copyright © 2024 21st Century Museum of Contemporary Art, Kanazawa. All right reserved.」
- The menu item 「サイトポリシー」 (`data_list.php?g=60&d=1`) is the personal-information regulation. It neither grants nor restricts content use.
- No reproduction, information-use or database prohibition was found.
- Only these facts are stored, in our own normalized form:
  - that smoking is permitted outside the building;
  - the location qualifier (広坂口付近);
  - the operator's factual address.
- If the operator objects or an information-use restriction appears, hold the source, re-review it and withdraw it.

## Independent facility-address anchor

- Official address source: the museum's access page (`data_list.php?g=7&d=1`), 「所在地：〒920-8509石川県金沢市広坂1-2-1」. Map services are not used for coordinates or smoking existence.
- Geocoding was reproduced locally:
  - tool: `@digital-go-jp/abr-geocoder@2.3.1` on Node 23.3.0, with no fuzzy flag;
  - data: a 15-ZIP Kanazawa/Nonoichi ABR download whose manifest equals `abr-manifest.sha256` (release `abr-kanazawa-nonoichi-2026-10-26:sha256:7be5d250…`);
  - no release registration, threshold or gate was changed.
- `listing-batch.json` → `abrg-output.json` → `anchor-evaluation.json`: `residential_detail`, **1/1 accepted** by the unchanged gate.
- The point `36.560334644, 136.657074317` is the official address's representative point. It is **not the smoking corner or 広坂口**. It becomes one `areaApproximate` spot with `locationArea.scope=facility`.
- Anchor rights: アドレス・ベース・レジストリ（デジタル庁）, 公共データ利用規約 第1.0版. It is credited in the attribution together with the operator page.

## Pinned release and deployment boundary

- CSV SHA-256 `5e51ca34698d860c8a3ab0d4a6fb8a100b43f45f73fc88b36b828f828c6064f2`, one record.
- Only this pinned reviewed release is approved; a changed page needs review.
- Cross-release validation is false; completeness is partial.

Registered through the shared reviewed-facility adapter. `test/kanazawa21-museum-source.test.ts` covers ingest → anchor → tile/detail. **Not promoted to production**: G5 publication approval for this source is not recorded.
