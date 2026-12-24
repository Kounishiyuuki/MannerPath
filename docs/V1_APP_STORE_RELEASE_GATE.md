# v1.0 App Store Release Gate

**SUBMISSION: BLOCKED** — Required rows below are OPEN until their evidence exists. Nothing in this document is PASS.

**2026-12-13 simplification ([ADR-0022](adr/0022-release-speed-and-proportionate-gates.md), maintainer decision):**
v1.0 ships **browse-first** (map, nearby, destination search, detail, Watch, widgets). The text-only new-place report
capability (2026-11-02 scope, #374/#375/#382) stays in the code and server but is **unavailable** in v1.0; G23, the
[owner decisions](release/submission-v1/text-reports/OWNER_DECISIONS.md) D1–D12 and P03 no longer block a browse-first
submission. Rows are now classed Required / Post-release / Retired (ADR-0022 §2.2). Deferred rows carry a reason and
residual risk (§3). The previous version of this file (text-only reports in v1.0) is in git history before this change;
its evidence statements are carried over below, not re-run. Photos stay v1.1 or later
([写真v1.1索引](release/submission-v1/PHOTO_V1_1_README.md)).

This change is documentation only: no product code, production runtime, published terms/policy or ASC entry changed.

## 1. Release scope

| Decision | v1.0 |
| --- | --- |
| Covered areas | Current production corpus (last bounded observation 6 sources / 513 spots, see G19) **plus** sources added through batched approval ([DATA_POLICY](DATA_POLICY.md#batched-source-approval-adr-0022-2026-12-13)). The 2026-10-24 data freeze is lifted. Store copy names only the areas actually live on the day of entry (G8) |
| Everywhere else | Honest empty state (`404 tileNotPublished` → 「この周辺に掲載中の場所はありません」) |
| Price / storefront | Free, Japan only |
| Reports / App Attest / photos | Code kept, **unavailable** (`/v1/config` `reports.available: false`, report and App Attest endpoints `503`). Activation is a later, separate decision with its own gate (§4) |
| Watch / widgets | Kept in v1.0; basic functions checked on a device (G15) |
| Copy | Never implies nationwide/complete coverage, current permission to smoke, exact pins for approximate places, or that reports/photos are available |

### 1.1 Browse-first data collection paths (checked 2026-12-13 by reading source on `main` 1f3f67c)

Stopping intake on the server is necessary but not sufficient; the binary itself must not send report data. Code
reading (not a runtime/device observation) found:

| Path | Finding | Evidence (source) | Status |
| --- | --- | --- | --- |
| Report submit | Only runs when `/v1/config` says `reports.available` | `ReportModel.swift` `submitOnce` guard `case .available(...) = availability` | Code read; signed-build runtime unverified |
| Saved/legacy pending resend | Same guard; a pending payload is never sent while unavailable | `ReportModel.swift` `submitOnce` (pending branch is after the guard) | Code read |
| App Attest key/attestation | `authorize` called only inside submit; `isSupported()` only when config is available+attested | `ReportModel.swift` `refreshAvailability`, `submitOnce` | Code read; `isSupported` is the local `device.isSupported` property (`ReportAuthorizer.swift`) |
| `installId` | Generated only while encoding a report | `ReportModel.swift` `ReportRequest.encoded(... installIDs.installID() ...)` | Code read |
| Report draft | Stored on device only | `ReportStorage.swift` | Not "collected" (Apple meaning) |
| Server | `/v1/reports`, `/v1/app-attest/*` answer `503` without App Attest values | [RELEASE_CHECKLIST §1](RELEASE_CHECKLIST.md) "Read-only v1, reports off" (local `wrangler dev`, 2026-10) | Historical; production re-check is G16 |
| Browsing traffic | Tile IDs z14–16 (not GPS), `/v1/config`, spot detail; IP and provider/platform logs; MapKit traffic to Apple; support e-mail outside the app | [APP_PRIVACY_INVENTORY](APP_PRIVACY_INVENTORY.md) | These paths remain and must be in the privacy answers (G2) |

Residual risks of browse-first (accepted for planning, not resolved):

- **Single server switch.** Setting production App Attest values would enable reporting in the shipped binary. Rule:
  production `REPORT_APP_ATTEST_APP_ID` stays unset until the report gate (§4) is met and the privacy answers are updated.
- **Visible but unavailable report entry points** (「受付停止」) could be read by App Review as an incomplete feature
  (Guideline 2.1). Decided 2026-12-20: hide them (§5); until that app change ships this risk stays open.
- Provider log retention is still UNKNOWN; it affects the privacy answers whether or not reports ship.

## 2. Gate

Status `DONE` needs the evidence named in the row; Simulator/CI evidence never closes a device row.
**User** = needs the maintainer. Class per ADR-0022: **Req** (Sev P0) blocks submission; **Post** (P2) = deferred after release (§3); **Ret** (P2) = retired from v1.0.

| ID | Area | Sev | Status | Current state and evidence (carried over) | Done when (browse-first) | Class | User | Ext |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| G1 | ASC record fields | P0 | OPEN | Values in [entry sheet](APP_STORE_CONNECT_ENTRY.md) §0, §2–3 | SKU, copyright holder entered in ASC | Req | yes | no |
| G2 | App Privacy labels | P0 | OPEN | Read-only proposal history in [inventory](APP_PRIVACY_INVENTORY.md) / [submission §2.2](APP_STORE_SUBMISSION.md); text-report candidate no longer applies to v1.0 | Maintainer approves answers for the browse-first paths of §1.1 (tile IDs, IP/provider logs, support mail); manifest/Privacy Report/policy/ASC agree. "Data Not Collected" only with evidence | Req | yes | no |
| G3 | Privacy policy | P0 | OPEN | Repository policy text describes report states; publication state not re-fetched | Published policy matches browse-first (incl. destination tile IDs, reports not offered). Publishing is a separate web change | Req | yes | no |
| G4 | Terms / EULA | P0 | OPEN | Standard Apple EULA recommended | Maintainer confirms standard EULA (#124 report terms not needed for browse-first) | Req | yes | no |
| G5 | Content Rights | P0 | OPEN | 6-source corpus/licences/attribution matched 2026-10-05; Taito notice and Watch licence link (#193) | Attribution/licence links seen on the signed build (iPhone + Watch); one maintainer rights sign-off for the shipped source batch | Req | yes | no |
| G6 | Age rating | P0 | OPEN | Browse-first has no UGC | Maintainer answers the current questionnaire (tobacco references, no UGC) and records Apple's rating | Req | yes | no |
| G7 | Export compliance | P0 | OPEN | Proposed: encryption Yes, exempt (OS-only) | Answered in ASC for the submitted build | Req | yes | no |
| G8 | Description, subtitle, keywords | P0 | OPEN | Text-report description no longer matches scope; read-only copy history in [V1_TOKYO_STORE_COPY](release/V1_TOKYO_STORE_COPY.md) | Copy matches live areas and browse-first capability on the day of entry; maintainer approves | Req | yes | no |
| G9 | Covered-area list outside the store | P2 | OPEN | App explains coverage varies + honest empty state | See §3 | Post | yes | no |
| G10 | Screenshots iPhone + Watch | P0 | OPEN | None final | Final-build captures with production data from a covered area, no report UI as a feature; approximate pins show 目安 | Req | yes | no |
| G11 | App Review contact | P0 | OPEN | Not in repo by design | Entered in ASC | Req | yes | no |
| G12 | Review Notes | P0 | OPEN | Text-report notes no longer match scope | Short notes: compliance purpose, covered areas, how to reach a covered area, reports not offered in this version | Req | yes | no |
| G13 | In-app support / privacy links on device | P2 | OPEN | Release-simulator navigation verified (#179) | Folded into G17 device run (A7); see §3 | Post | yes | no |
| G14 | Signing, App Group | P0 | OPEN | Earlier 1.0(3) preflight is history | Signed preflight passes (`apple-beta-preflight.sh <archive>`), App Group sharing seen in G15. App Attest live proof → §4 | Req | yes | no |
| G15 | Widget / Watch basic function on device | P0 | OPEN | No device PASS recorded | [Device run](release/V1_DEVICE_MIN_RUN.md) session B core rows W1, W2, WG2/S3/S4 (widget shows nearest), W5b (detail incl. approximate label) on the submitted build. Other Watch rows → §3 | Req | yes | no |
| G16 | Production runtime truth | P0 | OPEN | Staging intake stopped/fail-closed 2026-11-05; production not re-checked | Day of entry: production `/v1/config` `reports.available: false`, report/App Attest `503`, photos off; smoke passes | Req | yes | no |
| G17 | First launch, location, offline | P0 | OPEN | No final-build device evidence | Device run session A core rows P1, P4, D1/D3, P10, P14, P8/P9b, AI1 and step A7 (links) on the submitted build | Req | yes | no |
| G18 | Accessibility on device | P2 | OPEN | Simulator UI/visual tests (#265), Reduce Motion (#191) | See §3. ASC accessibility answers claim only observed support | Post | yes | no |
| G19 | Published data and quality | P0 | OPEN | Historical bounded scan 513 IDs / 81 tiles; not current | (a) existing automated validation/publication checks pass for the shipped corpus, (b) public GET count of published spots per area, (c) ≥1 representative place per area opened on the signed build (detail, attribution, precision label). No new audit tooling | Req | yes | no |
| G20 | App Review risk | P0 | OPEN | 1.4.3 / 2.1 / 5.1.1 mitigations in [submission §7](APP_STORE_SUBMISSION.md) | Maintainer accepts residual risk incl. §1.1 report-entry risk, in the single sign-off | Req | yes | no |
| G21 | Build to submit | P0 | OPEN | `main` declares 1.0 build 8; not a signed archive PASS | One build passes G14/G15/G17; submitted build = source version | Req | yes | no |
| G22 | In-app covered-area list | P2 | OPEN | Not implemented | See §3 | Post | no | no |
| G23 | Text-only new-place report terms and review (#124) | P2 | OPEN | All evidence statements of 2026-11-05 unchanged; nothing approved | Moved to the report activation gate (§4). Not a v1.0 condition | Ret (v1.0) | yes | no |

### 2.1 Single sign-off

All maintainer-only rows (G1–G8, G10–G12, G19 (c), G20) are closed in **one** sign-off record per submission
candidate, with the evidence each row names. A sign-off never marks a row whose evidence is missing.

## 3. Deferred to after release (reason and residual risk)

| Item | Reason for deferral | Residual risk | Revisit |
| --- | --- | --- | --- |
| G9 support-page area list | Store copy and in-app empty state already state coverage limits | Users may install from an uncovered area and find nothing | First public-site update after release |
| G13 links on device | Same links pass in Release simulator; A7 of the device run touches them anyway | A device-only mail-compose failure goes unnoticed until a user reports it | G17 run, else first update |
| G15 other Watch rows (W2c reinstall, W3 offline, W5 >1 h stale, W9/W10 large text/VoiceOver) | Rare states; staleness is labelled; recovery by opening the iPhone | Watch may show stale or poorly scaled data in edge states | 1.0.1 device run |
| G17 other rows (search typing L1/L2/L5, sheet sizing U1/U3) | Covered by simulator UI tests; visual issues are recoverable | Minor device-only layout/search glitches | 1.0.1 |
| G18 VoiceOver / largest text on device (A1, A1W, P17, L7, L8, U5, U7) | Simulator accessibility audit passes; ASC claims nothing unobserved | Device-only accessibility defects affect assistive-technology users | 1.0.1, before claiming any accessibility feature |
| G22 in-app area list | Feature, not a correctness gate | Same as G9 | Product backlog |
| Security: Apple URL parser permits HTTP | Shipping config/ATS/preflight already block HTTP | A future misconfiguration would rely on preflight | Focused change (already P2) |

## 4. Report activation gate (separate, after v1.0)

> **Superseded for 1.1 by [release/REPORT_ACTIVATION_PLAN.md](release/REPORT_ACTIVATION_PLAN.md) §3 (2026-12-24):** five
> required items; D11 pre-proof, a staging E2E rerun and the full device session C are replaced by monitoring on
> Workers Free, reuse of the 2026-11-05 evidence and one end-to-end device run. Retention keeps the 5-minute bounded
> cron. Photo-backed reports are deferred (no Workers Paid).

Activation of the existing report capability requires, as one work unit and one sign-off: #124 terms + D1–D12,
P03 retention operation, edge rate limit, App Attest live proof on the signed build (old G14 part), device run
session C, privacy/age-rating/policy updates for report collection, and `RELEASE_CHECKLIST.md` §4 "before report
intake" items. The 2026-11-05 evidence (staging App Attest 201, 2 pending) is reused, not repeated.

## 5. Maintainer decisions (2026-12-20)

- **Report entry points are hidden in v1.0** (app code change in a separate PR; capability and tests kept, enabled
  later by the §4 gate). Store copy must match what is usable.
- **Watch scope:** nearby sync from iPhone, distance, bearing, detail, widgets and the Apple Maps hand-off. Real-time
  sync of a far iPhone destination or walking route is not a v1.0 requirement.
- **Data priority:** Kanazawa (富樫・円光寺・泉野・山科・野々市 area first), including restaurants, hotels and
  commercial facilities with source-evidenced smoking places; one batched approval per source batch.
- Still open: which sources enter the first batch.

## 6. Submission rule

1. All Req rows `DONE` with evidence; Post rows recorded in §3 (already done by this document) — no Post row is PASS.
2. G8 and G16 re-checked on the day of entry.
3. Maintainer: Add for Review → Submit (manual release). Nothing in this repository performs it.
