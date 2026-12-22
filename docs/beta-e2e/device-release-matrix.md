# v1 physical-device, signing and TestFlight readiness matrix

The run sheet for the first signed build: what the repository already proves, what only a
physical device or a signed/TestFlight build can prove, and what only the maintainer's Apple account
can do. Row IDs (P*, W*, G*, WG*, S*, A*) are the ones in [`BETA_E2E_CHECKLIST.md`](../BETA_E2E_CHECKLIST.md),
which keeps the simulator/automation history. This file supersedes its "Physical-device procedure"
for v1 (production, nationwide, read-only; reports unavailable).

Audited 2026-10-09 on `main` `a37fdcf`; device results for TestFlight 1.0 (2) recorded 2026-10-14 (§0).
Writing this file ran nothing on a device and changed nothing in Apple Developer / App Store Connect / Cloudflare.
Additions for 1.0 (6) on `main` `eb4ed96` (Kanazawa → 上野 completion, photo form and PhotosPicker, #330 interrupted
upload, open P0 list, final checklist): [`V1_FINAL_DEVICE_E2E.md`](../release/V1_FINAL_DEVICE_E2E.md). Its results are Simulator only.

**Result column.** Only `PASS 1.0 (N)`, `FAIL 1.0 (N)`, `PARTIAL 1.0 (N)` (some expectations observed; the
note says which are still open) or empty (not run). A result always names the build it was observed on, and a
row is never filled from simulator, unit-test or source evidence. `python3 scripts/test-device-release-matrix.py`
(run by `make contract`) enforces this.

## 0. Build history and observed device results

| Build | Source | Uploaded | Device result |
| --- | --- | --- | --- |
| 1.0 (1) | `main` after #252 | yes | superseded by 1.0 (2); no device rows recorded |
| 1.0 (2) | `main` `2c133ba` (#254, #255; **not** #259) | 2026-10-14, signed preflight passed | rows marked `1.0 (2)` below |
| 1.0 (3) | `main` `e7a4654` (#259 live search, #263 search sheet, #265, #267) | 2026-10-15, signed + `--distribution` preflight passed | none yet; run sheet §9 |
| 1.0 (7) | #348 build bump; current main also includes later #349 UI changes | TestFlight use reported in #349; no archive/processing evidence inspected in this audit | Qualitative usability feedback only; no row-level PASS. See [2026-10-31 audit §1](../release/V1_APP_STORE_GATE_AUDIT_2026-10-31.md#1-testflight-10-7の証拠) |

Observed by the maintainer on an iPhone with TestFlight 1.0 (2), production API, standing in Kanazawa
(device model, iOS version and time were not recorded; record them from Build 3 on):

| Observation | Row |
| --- | --- |
| "上野駅" found from Kanazawa | D1 |
| 上野駅 set as destination | D2 |
| Smoking places around Ueno shown | D3 |
| Place detail opened from the list | P10 (partial) |
| Distance, bearing and official confirmation shown in the detail | P10 (partial), D4 |
| Apple Maps directions opened | P14 |
| Distant destination shows the "no walking detour" message instead of a routing failure | D5 |

Everything else in §4 is **not yet observed on a device**, including every Watch, widget, VoiceOver,
large-text, offline/cache, location-permission and first-launch row.

Observed by the maintainer, reported 2026-11-21. Build: `main` `159bee8`, Release configuration, **development
signed** (Apple Development, team `58A7G4U27M`; not a TestFlight build), `1.0 (8)`, production API. Installed with
`devicectl` on iPhone 16 Pro (iOS 27.2) and on Apple Watch Series 9 (watchOS 26.6) on 2026-11-18.
`check-apple-beta-artifact.py` exited 0 on this app; it reports App Attest `development` because of the signing.
Location and local time were not recorded.

| Observation | Row |
| --- | --- |
| iPhone basic use reported without problems; the steps and screens were not itemised | none (no row-level PASS) |
| 「喫煙所を追加」 shows that new-place submissions are paused (production intake closed) | note only; R1 (detail/About text) not observed |
| Apple Watch: detailed checks deferred, because too few places are published around Kanazawa | W1–W10, A1W stay open |

No §4 row changes result from this run.

Observed by the maintainer, reported 2026-12-22. Build: **TestFlight 1.0 (8)** (archive from `main` `5611196`,
uploaded 2026-12-21 through Xcode Organizer with cloud-managed Apple Distribution signing; distribution
entitlements in the export log: App Attest `production`, `get-task-allow` 0). Kept as the v1.0 release candidate.

| Observation | Row |
| --- | --- |
| iPhone: every behavior the maintainer checked worked; the steps were not itemised | none (no row-level PASS) |
| No 「喫煙所を追加」 or other report entry is shown | R1 (as reported; individual screens not itemised) |
| Widget: no problem in the range used; families and update/tap steps not itemised | none (B2b not itemised) |
| Apple Watch: not checked (device not at hand); Watch store screenshots not taken | W1–W10, A1W stay open |

No §4 row is marked PASS from this report except the R1 observation above.

## 1. Target inventory (from `xcodebuild -showBuildSettings`, Debug and Release identical unless noted)

| Target | Bundle ID | Min OS | Family | Entitlements (source) | Signing |
| --- | --- | --- | --- | --- | --- |
| `MannerPath` (iPhone app) | `com.kounishiyuuki.MannerPath` | iOS 18.0 | 1 | App Group `group.com.kounishiyuuki.MannerPath`; `devicecheck.appattest-environment = development` | Automatic, team `58A7G4U27M` (project level, Personal team — provisional) |
| `MannerPathWidgets` | `com.kounishiyuuki.MannerPath.widgets` | iOS 18.0 | 1 | App Group | Automatic, inherited team |
| `MannerPathWatch Watch App` | `com.kounishiyuuki.MannerPath.watchkitapp` | watchOS 11.0 | 4 | App Group | Automatic, inherited team; `WKCompanionAppBundleIdentifier = com.kounishiyuuki.MannerPath` |
| `MannerPathWatchWidgets` | `com.kounishiyuuki.MannerPath.watchkitapp.widgets` | watchOS 11.0 | 4 | App Group | Automatic, inherited team |

Version `MARKETING_VERSION 1.0`, build `CURRENT_PROJECT_VERSION 2` on all four (raise per upload; Build 3 is §8).
No `PROVISIONING_PROFILE_SPECIFIER` pinned. App Attest environment: TestFlight/App Store builds use
production regardless of the `development` value in the source file (Apple behavior; observed in the signed
1.0 (2) export: `appattest-environment = production` on the iPhone app).

### Debug vs Release

| Item | Debug | Release |
| --- | --- | --- |
| `MANNERPATH_API_BASE_URL` | unset (cache-only Nearby; tests pass an override) | `https://mannerpath-api-production.happywestyuki.workers.dev` |
| `MANNERPATH_PUBLIC_SITE_URL` | unset (links hidden) | `https://kounishiyuuki.github.io/MannerPath/` |
| `SWIFT_ACTIVE_COMPILATION_CONDITIONS` | `DEBUG` | none |
| Watch UI-test hooks (`--mannerpath-watch-ui-test`, `MANNERPATH_WATCH_UI_TEST_*`) | compiled in (`#if DEBUG`) | compiled out; the preflight fails if the strings are in a binary |
| Entitlements | same files | same files |
| localhost / `http://` | none in app sources/plists (UI-test scripts pass `http://127.0.0.1:8787` only to Debug test builds) | rejected by the preflight in every embedded Info.plist, nested values included |

## 2. Automated release gate (repo side, no account needed)

`make apple-beta-preflight` → `scripts/apple-beta-preflight.sh` (no argument): unsigned
**Release archive** for `generic/platform=iOS` from the committed settings (overrides refused), then
`scripts/check-apple-beta-artifact.py --unsigned-build`. With a signed `.xcarchive`/`.app` argument it
reads signed entitlements and embedded profiles instead. Both modes then require
`security-secret-scan.py --artifact` on that same app (including embedded bundles); suspects or scanner
execution errors fail the whole preflight. The output must show artifact files > 0 and suspects = 0.
Fail-closed correctness checks:

| Check | Unsigned | Signed |
| --- | --- | --- |
| Four bundles embedded (iPhone widget, Watch app, Watch widget) with exact bundle IDs | ✓ | ✓ |
| Watch `WKCompanionAppBundleIdentifier` = iPhone app | ✓ | ✓ |
| Version / build present and identical in all four | ✓ | ✓ |
| `MannerPathAPIBaseURL` = production HTTPS origin; `MannerPathPublicSiteURL` = Pages origin (iPhone required; any bundle that carries either key must use the same canonical value) | ✓ | ✓ |
| Every Info.plist at any depth (iPhone, Watch, both widgets, any other extension/framework), nested dict/array values: URLs parsed — HTTPS only; no `localhost`/`*.localhost`; no IP-literal host (127.0.0.0/8, `::1`, IPv4-mapped loopback, private, link-local, numeric forms); no secret-looking key (`apiKey`, `APIToken`, `client_secret`, `Authorization`, `Bearer`, `pepper`, … case/separator-insensitive; public origins and bundle IDs exempt) | ✓ | ✓ |
| Project build settings, every target and configuration: no secret-looking setting name; Release has no `DEBUG` condition; exactly one Release target sets the canonical origins | ✓ | ✓ |
| No Debug UI-test hook strings in any bundle executable or dylib; no `*.debug.dylib` / `__preview.dylib` anywhere in the artifact | ✓ | ✓ |
| `NSLocationWhenInUseUsageDescription` on iPhone and Watch; no `NSLocationAlways*` in any bundle; widgets/other extensions carry no `NSLocation*` / `NSWidgetWantsLocation` | ✓ | ✓ |
| `UIDeviceFamily [1]`; AppIcon in `CFBundleIcons`, `Assets.car`, 1024 px rendition (iPhone, Watch) | ✓ | ✓ |
| `PrivacyInfo.xcprivacy` in both app hosts | ✓ | ✓ |
| App Group `[group.com.kounishiyuuki.MannerPath]` in all four | source files | signed code signature + embedded profile |
| App Attest entitlement on iPhone app | source file | signed, and equal to profile |
| Code signature valid, `DTPlatformName` device, profile team/app ID match | — | ✓ |
| Distribution signature, all four bundles: profile without `ProvisionedDevices`, `get-task-allow` false, `beta-reports-active` true; iPhone App Attest `production` (`check-apple-beta-artifact.py --distribution`, exported App Store Connect app only) | — | opt-in |

Release-configuration evidence and its limit: with no argument the wrapper itself archives
`-configuration Release` (a fixture test pins this contract and the override refusal), and the output says so.
For an artifact supplied by path the checker sees only structure — no Debug/preview dylib, no Debug-only hook
strings, the Release-only origins present — and prints `Release configuration: NOT PROVEN`; Xcode records no
build configuration in the bundle, so that is absence of Debug traces, not proof of a Release build. The
maintainer's own Organizer/`xcodebuild archive` record is the evidence for a signed archive. URL checks
cover Info.plist values; strings compiled into executables are not URL-parsed.

Failure fixtures: `python3 scripts/test-apple-beta-preflight.py`. Other repo gates: `make apple-validate`
(iOS + Watch tests, Watch build, Release built-plist origin check), `make contract`.

Not automated (and why): `ITSAppUsesNonExemptEncryption` is absent by design until the export-compliance
decision (`APP_STORE_SUBMISSION.md` §4; answered in App Store Connect per build, T5); localisation completeness is covered by the Japanese UI tests.

## 3. Report gate (read-only v1)

Expected and checked: production `REPORT_ATTESTATION=required` (`services/api/wrangler.jsonc`), no App Attest
values, so live `/v1/config` returns `reports.available: false` (read-only GET, 2026-10-09). The client maps it
to unavailable (`unavailableConfigDisablesSubmission`); there is no unattested fallback on a `required`
deployment (`appAttestDeploymentOnAnUnsupportedDeviceIsUnavailableNotDowngraded`). Device check is R1 below.
Do **not** enable reporting for this run. Future report intake (P21/P23 on the disposable E2E environment,
`OPERATIONS.md`, `REPORT_APP_ATTEST_ENVIRONMENT=production` for TestFlight) is a separate lane after v1.

## 4. Physical-device matrix

Record per row: device model + OS, build `CFBundleVersion`, signing type (development / TestFlight),
local time, PASS/FAIL, screenshot on failure. Severity: **P0** blocks TestFlight distribution to testers /
submission; **P1** blocks App Store submission; **P2** recorded, does not block.
Environment for every row: signed Release build pointing at production (`§2` signed preflight passed),
iPhone paired with the Watch, standing inside published coverage unless the row says otherwise.

### iPhone

| # | Precondition | Steps | Expected | Evidence | Sev | Result |
| --- | --- | --- | --- | --- | --- | --- |
| P1 | App deleted | Install, launch | Eligibility notice first, Japanese on a Japanese device | screenshot | P0 | |
| P3 | P1 | Tap "確認しました"; force-quit; relaunch | Nearby; notice not shown again | — | P1 | |
| P4 | Location not determined | Open Nearby; tap "現在地を使用"; allow While Using | Prompt only after the tap; results load from production | screenshot | P0 | |
| P5 | Location denied | Deny; tap "設定を開く"; re-allow; return | Denial message; Settings opens app page; results after re-allow | — | P1 | |
| P7 | Precise Location off | Relaunch Nearby | Approximate warning; results still load | screenshot | P1 | |
| P10 | Loaded | Map, list, row → detail, pin → detail | Type, distance, bearing, access, freshness, last verified, attribution | screenshot | P0 | PARTIAL 1.0 (2): row → detail with distance, bearing, official confirmation (destination area). Open: pin → detail, type, access, freshness, last verified, attribution, device-location area |
| P11 | Loaded | Each filter; clear | Empty state then results; unknown support not hidden | — | P1 | |
| P12/P13 | Online | Search a destination; pick result | Results with detour minutes; unconfirmed marked | — | P1 | PARTIAL 1.0 (2): distant search and pick (D1–D3). Open: a walkable destination with detour minutes (D6) |
| P14 | Detail open | Walking directions | Apple Maps opens at the spot | — | P0 | PASS 1.0 (2) (from a destination-area detail; confirm the pin lands on the spot on Build 3) |
| P15 | Detail open | Open attribution / Data & Privacy, privacy and support links | Source + licence; Pages links open | — | P1 | |
| P8/P9b | Data loaded | Airplane mode; force-quit; relaunch | Cached list, distance, bearing, freshness; failure message honest | screenshot | P0 | |
| P9c | Fresh install, airplane mode | Launch | "読み込めませんでした"; not "no places" | screenshot | P1 | |
| P9d | Outside published coverage | Load | Honest empty/coverage state | screenshot | P1 | |
| P17 | Largest accessibility text | Every screen | All actions reachable by scrolling | — | P1 | |
| A1 | VoiceOver on | List rows, pins, filters, detail | Labels + values read in a sensible order; all operable | notes | P1 | |
| P16a | Dark and light appearance | Nearby, detail, Data & Privacy | Legible, no invisible text | screenshot | P2 | |
| P24 | Loaded, detail open | Background ≥10 min; return | Detail still open, location refresh, no crash | — | P1 | |
| R1 | Production (reports off) | Open map, list, detail and About | v1.0 Release compiles reporting off (`MANNERPATH_REPORTS_ENABLED` unset): no 「喫煙所を追加」, no 「新規申請の受付停止中」, no report section, no report/App Attest request while browsing. The server-side pause text applies only to report-enabled builds (2026-12-21) | — | P0 | |
| AI1 | First run on the paid team | Launch app | No crash at launch. Smoke only: it is **not** provisioning evidence — that is the T3 signed preflight output plus G2/S1–S2 and WG2/S3–S4 | — | P0 | |

### Apple Watch

| # | Precondition | Steps | Expected | Evidence | Sev | Result |
| --- | --- | --- | --- | --- | --- | --- |
| W1 | Clean install, iPhone Nearby not yet opened | Open Watch app | First-use notice → "open iPhone to sync" | screenshot | P0 | |
| W2 | iPhone Nearby loaded | Open Watch app | Same nearby places; sync time | screenshot | P0 | |
| W2b | W2, then Watch app quit | Turn iPhone Bluetooth off/on; reopen iPhone Nearby; reopen Watch | Snapshot updates after reconnect | — | P1 | |
| W2c | W2 refreshed at least twice so the Watch holds revision > 1; note the Watch's first place and sync time. Owner-chosen reinstall of the **iPhone app only**; the Watch app and its saved data stay installed | Delete and reinstall the iPhone app only (keep the Watch app and its data); open iPhone Nearby on device location and refresh; open Watch, use its sync action; if unchanged, refresh iPhone again and reconnect (Bluetooth off/on); recheck after > 1 h without a new sync | Record whether the Watch reaches the new corpus and after how many iPhone refreshes. Until it does, the old places must be labelled old (never a current sync time). Whether WC application context survives the reinstall is **unverified**: the iPhone journal (`outgoing-watch-v1.json`) is lost, so if the context is lost too, revisions restart at 1 and the Watch ignores them (`WatchStore.acceptSnapshot`) | notes | P0 | |
| W3 | W2; iPhone off/out of range; Watch Wi-Fi/cellular off | Force-quit; reopen | Cached places and filters remain | — | P0 | |
| W5 | W3 for > 1 h | Reopen | Labelled old; no current distance from an old fix | screenshot | P0 | |
| W5b | Snapshot holds exact, approximate and unknown-precision spots | Open each detail | Approximate is visibly approximate; unknown never presented as exact | screenshot | P0 | |
| W4/W6/W7 | Outdoors | Top three; each filter; walk and refresh twice | ≤ 3 rows; empty + clear; bearing turns plausibly | notes | P1 | |
| W8 | Place detail | Directions | Apple Maps opens at the destination | — | P1 | |
| W9/W10 | Large text on Watch | Crown to last row in list and detail | No clipped action; long Japanese names wrap | screenshot | P1 | |
| A1W | VoiceOver on Watch | List, detail, filters, stale message, Directions | Read and operable | notes | P1 | |

### Widgets and App Group (proves `iPhone writes → widget reads → Watch receives`)

| # | Precondition | Steps | Expected | Evidence | Sev | Result |
| --- | --- | --- | --- | --- | --- | --- |
| G5 | Fresh install, Nearby not opened | Add small widget | "Nearby data unavailable" | screenshot | P1 | |
| G1 | — | Add small, medium Home Screen and Lock Screen rectangular | Each renders | screenshot | P1 | |
| G2/S1/S2 | iPhone Nearby loaded | Look at widgets | Same first unfiltered place, distance, verification text as the app (App Group shared on device) | screenshot | **P0** | |
| G3/G3b | G2 with an approximate / unknown-precision first place | Look at widget | Approximate stays visibly approximate; unknown verification says unknown | screenshot | P0 | |
| G4 | App unopened > 1 h | Look at widget | "Nearby data is old"; no distance | screenshot | P1 | |
| G6/G7 | Each state | Tap | Opens Nearby / spot detail (also when filtered out) | — | P1 | |
| G8 | Airplane mode | Reload widget | Renders saved state; no widget location prompt or Location Services entry | — | P1 | |
| G10 | — | Nearby loaded, then compare widget timeline after next app refresh | Widget updates after the app writes (reload timing ≤ the system budget; note observed delay) | notes | P2 | |
| WG1 | — | Smart Stack + rectangular complication on a face | Entry added and renders | screenshot | P1 | |
| WG2/S3/S4 | W2 done | Look at Watch widget | Same first place as Watch app, "From iPhone", verification age | screenshot | **P0** | |
| WG3 | iPhone away > 1 h | Look | "Old data from iPhone"; clean install: "Open iPhone app to sync" | screenshot | P1 | |
| WG4/WG6 | — | Tap entry | Watch app opens; no widget location prompt | — | P1 | |

App Group fallback (by design, no crash): if the container is unavailable the iPhone skips the glance write and
the widget stays "unavailable"; the Watch keeps a private cache. A widget stuck on "unavailable" / "Open iPhone app
to sync" after a successful load therefore means a provisioning failure (S2/S4), not a data problem.

### Destination search regression (#254 dual-region search, #255 route states, #259 live search)

Automated cover (simulator/unit, not device evidence): `RouteSearchTests` —
`namedDistantDestinationOutranksNearbyResultsForTheSameQuery`, `genericQueriesKeepNearbyResultsFirstAndDuplicatesCollapse`
(#254); `distantDestinationIsTooFarRatherThanUnavailable`, `destinationWithoutSavedPlacesIsNotReportedAsRoutingFailure`,
`walkingDistanceGate*` (#255); `liveSearch*`, `emptyOrDeletedQueryNeverSearchesAndClears`,
`lateOlderAnswerNeverReplacesNewerMatchesWhichStayVisibleWhileTyping`, `failedLiveSearchIsShownAndCanBeRetried`,
`submittingTheTypedQueryDoesNotSendASecondRequest`, `choosingAMatchCancelsAPendingLiveSearch` (#259); UI tests
`testDestinationSuggestionsAppearWhileTyping`, `testDestinationSearchCanBeOperated`,
`testOutsideJapanDestinationLoadsPublishedTokyoPlaces` (real MapKit + production tile).

| # | PR | Precondition | Steps | Expected | Sev | Result |
| --- | --- | --- | --- | --- | --- | --- |
| D1 | #254 | In Kanazawa (or any place far from Tokyo), online | Type "上野駅" and search | 上野駅 (Tokyo) is the first match, above local stations | P0 | PASS 1.0 (2) |
| D2 | #254 | D1 | Tap the match | Destination row shows 上野駅; device-area places are replaced | P0 | PASS 1.0 (2) |
| D3 | #254 | D2 | Look at map and list | Published Taito places around Ueno appear on map and list | P0 | PASS 1.0 (2) |
| D4 | — | D3 | Open a place | Distance/bearing are labelled as from the destination, not the device; official confirmation shown | P0 | PARTIAL 1.0 (2): distance, bearing, official confirmation seen; the "from the selected destination" wording not recorded |
| D5 | #255 | D2 (destination beyond walking range) | Look under the destination row | 「目的地が現在地から遠いため、徒歩の寄り道は計算しません。直線距離と方角で表示します。」; no 「徒歩ルートを利用できません」 failure text | P0 | PASS 1.0 (2) |
| D6 | #255 | Destination within walking range of the device, with places nearby | Pick it | 「徒歩での寄り道を確認中です…」 then places ranked with added walking minutes | P1 | |
| D7 | #255 | Destination within range but no published places nearby | Pick it | Empty-list explanation only; no routing-failure text | P1 | |
| D8 | #254 | Kanazawa | Search "カフェ" | Nearby cafés first; distant ones after; no duplicates; ≤ 8 matches | P1 | |
| L1 | #259 | Build 3; online | Type "上野" one character at a time, do not press search | Matches appear while typing (≈0.3 s after the last key); keyboard stays up; matches are tappable | P0 | |
| L2 | #259 | L1 | Keep typing "上野駅" quickly, then pause | Earlier matches stay visible until the newer answer replaces them; an older answer never comes back | P0 | |
| L3 | #259 | L1 | Press the keyboard search key after the matches appear | No flicker or second result change (one request) | P1 | |
| L4 | #259 | Matches shown | Delete the whole query | Matches disappear; no search for an empty query | P1 | |
| L5 | #259 | Matches shown | Tap a match while still typing | Destination is set; no late match list reappears | P0 | |
| L6 | #259 | Airplane mode | Type a query | Failure message, existing destination kept; after airplane off, typing again searches | P1 | |
| L7 | #259 | VoiceOver on | Type with the on-screen keyboard, swipe to a match, double-tap | Matches are announced and selectable | P1 | |
| L8 | #259 | Largest accessibility text | Type and pick | Matches readable and reachable by scrolling | P1 | |

### Search sheet refresh regression (#263, only if it is merged before Build 3)

Skip this table when the Build 3 commit does not contain #263. Its UI tests (`NativeSearchSheetUITests`) run outside
`make apple-validate`, so these rows are the device evidence.

| # | PR | Precondition | Steps | Expected | Sev | Result |
| --- | --- | --- | --- | --- | --- | --- |
| U1 | #263 | Build 3 with #263; online | Drag the sheet between medium and large, then back | Both detents reachable; map stays usable at medium | P0 | |
| U2 | #263 | U1 | Tap search, type "上野", pick a match | Matches scroll into view when typing starts; picking dismisses search and the keyboard; destination row shown | P0 | |
| U3 | #263 | Destination set | Read the list | Names and distance lead each row; route/precision/freshness warnings and 「約」/approximate notes still shown | P0 | |
| U4 | #263 | Filters that match nothing | Apply, then clear | Empty state with a working clear action; list recovers | P1 | |
| U5 | #263 | Settings → Accessibility → Reduce Transparency on | Open the sheet | Solid readable background; text contrast kept | P1 | |
| U6 | #263 | iOS 18–25 device if available (iOS 26 otherwise, note the version) | Open the sheet in Light and Dark | Sheet surface readable in both; no clipped controls | P1 | |
| U7 | #263 | Largest accessibility text, VoiceOver on | Search, swipe to a match, double-tap | Rows readable by scrolling; matches announced and selectable; targets ≥ 44 pt | P1 | |

### API, cache and offline procedure

Run in this order on one install; each step's evidence is a screenshot and the local time.

1. **API fetch** (P4/P10): online, inside coverage, tap 「現在地を使用」. Expect 「近くの場所の情報を更新しました。」 and
   places. Optional: *Settings → Privacy & Security → App Privacy Report* afterwards lists only the production API
   host and Apple hosts (§6 item 4).
2. **Cached display** (P8/P9b): airplane mode, force-quit, relaunch. Expect the same places with distance, bearing
   and freshness, and an honest "couldn't refresh" message; never "no places".
3. **No cache** (P9c): delete the app, reinstall from TestFlight, airplane mode before first launch. Expect
   「読み込めませんでした」, not the no-published-places state.
4. **Destination while offline** (L6): with step 2's cache, search a destination. Expect a search failure that
   keeps the cached area.
5. **Recovery**: airplane off, pull/refresh. Expect a new update time.
6. **Watch/widget follow-on** (W2, W3, G2, G8): after step 1, check the Watch and the widget, then repeat step 2's
   airplane mode on both.

Automated cover (not device evidence): `testCachedResultsRemainAndFailureIsExplained`,
`testNoCacheAndNoBackendIsDistinctFromNoPublishedPlaces`, `NearbyPersistenceE2E`, `TileSync` tests.

### Not yet observed on any device (open after 1.0 (2))

- **Widgets / App Group**: G1–G10, WG1–WG6. The P0 rows G2/S1–S2, G3/G3b and WG2/S3–S4 are the only proof that the
  App Group works in a signed build; the signed entitlements alone do not prove it.
- **Watch**: W1–W10, A1W. W1, W2, W2c, W3, W5, W5b are P0.
- **VoiceOver and large text**: A1, A1W, P17, W9/W10, L7, L8.
- **iPhone**: P1, P3–P5, P7, P8/P9b, P9c, P9d, P11, P15, P16a, P24, R1, AI1, D6–D8.

## 5. TestFlight preflight

| # | Item | Repo state | Owner |
| --- | --- | --- | --- |
| T1 | Paid Developer Program; team ID; change project-level `DEVELOPMENT_TEAM` if not `58A7G4U27M` (reviewed PR) | provisional Personal team | **MAINTAINER ACTION** |
| T2 | Register 4 App IDs, App Group on all four, App Attest on iPhone app (Xcode automatic signing or one deliberate `-allowProvisioningUpdates` archive) | entitlements READY | **MAINTAINER ACTION** |
| T3 | Signed Release archive → `./scripts/apple-beta-preflight.sh <archive>.xcarchive`; save output (no profiles/certificates) | script READY | MAINTAINER ACTION (needs T1–T2) |
| T4 | Raise `CURRENT_PROJECT_VERSION` per upload; all four equal (preflight enforces) | 1.0 (2) | repo PR |
| T5 | Upload via Organizer; answer export compliance for the build in App Store Connect (`APP_STORE_SUBMISSION.md` §4). Required **before the build can go to any tester** (it stays "Missing Compliance" until answered), so it is P0, not a post-TestFlight item | `ITSAppUsesNonExemptEncryption` absent | **MAINTAINER ACTION** · SIGNED BUILD (in App Store Connect) |
| T6 | Privacy manifests, usage descriptions | both hosts carry `PrivacyInfo.xcprivacy`; When-In-Use string on iPhone and Watch (preflight) | AUTOMATED |
| T7 | Support/privacy URLs | Release Pages origin (preflight); live links #179 | AUTOMATED |
| T8 | Icon | 1024 px rendition both hosts (preflight); physical appearance → device | AUTOMATED + PHYSICAL |
| T9 | Locales | `en` development, `ja` | AUTOMATED (UI tests) |
| T10 | Internal testers; external testers need Beta App Review info | — | **MAINTAINER ACTION** · TESTFLIGHT ONLY |

## 6. Signed-binary privacy / artifact evidence (TESTFLIGHT ONLY or signed archive)

1. Xcode Organizer → archive → *Generate Privacy Report*; save the PDF. Expect only Apple frameworks plus GRDB
   (`Package.resolved`, 7.9.0); compare with `APP_PRIVACY_INVENTORY.md` §"Privacy manifests".
2. Included SDKs / embedded frameworks: `find <archive>/Products/Applications/MannerPath.app -name '*.framework'`
   and `otool -L` on each executable; anything beyond system frameworks and GRDB (static) is a finding.
3. Entitlements: the signed preflight output (all four bundles) and
   `codesign -d --entitlements - <bundle>`; the TestFlight build's App Attest environment is production.
4. Network destinations: on device, *Settings → Privacy & Security → App Privacy Report* after one browse
   session; expect only the production API host, Apple Maps/MapKit and the Pages host when links are opened.
5. Record results in `PRODUCTION_PRIVACY_AUDIT.md` (security/privacy decisions stay in that lane).

## 7. Release blocker classification (2026-10-09)

Severity (when it blocks) and class (who/what can produce the evidence) are separate axes. Every §4 row keeps
its own severity; this section only groups them.

| Severity | Items |
| --- | --- |
| P0 — before the build goes to any tester | T1–T3 signed archive + signed preflight; T5 upload **and export-compliance answer**; §4 P0 rows: P1, P4, P10, P14, P8/P9b, R1, AI1, W1, W2, W2c, W3, W5, W5b, G2/S1–S2, G3/G3b, WG2/S3–S4 |
| P1 — before App Store submission (may follow the first TestFlight) | every §4 P1 row (iPhone, Watch, widgets, A1/A1W VoiceOver, P17/W9/W10 large text), T10 external testers, §6 privacy report and SDK/entitlement inventory, physical icon appearance, final export-compliance/territory re-check for the submitted build |
| P2 — recorded, not blocking | P16a, G10, `nearby-spots.json` fixture in bundle (`APPLE_DISTRIBUTION_READINESS.md` §3) |

| Class | Items |
| --- | --- |
| AUTOMATED (repo, no account) | §2 unsigned Release archive + artifact/build-setting checks and fixtures, Debug/Release origin check, iOS/Watch tests, T6–T9 repo side; live `reports.available:false` (read-only GET) |
| PHYSICAL DEVICE ONLY | every §4 row |
| MAINTAINER ACTION | T1, T2, T3, T5, T10; App Store Connect record, legal/privacy signoff (`RELEASE_CHECKLIST.md`) |
| SIGNED BUILD (no TestFlight needed) | T3 signed preflight (signature, profiles, App Group, App Attest entitlement), §6 items 2–3 on the signed archive, AI1 |
| TESTFLIGHT ONLY | T10 tester distribution, App Attest production environment of the distributed build, §6 items 1 and 4 for the distributed build |
| APP STORE BEFORE SUBMISSION | all P1 above closed, final export-compliance/territory decision for the submitted build, screenshots/Review Notes and legal signoff (`APP_STORE_SUBMISSION.md`) |

## 8. Build 3 distribution checklist (steps 1–7 done 2026-10-15; step 8 upload done, App Store Connect processing/compliance pending; 9–10 not started)

Build 3 is the first build with #259 live search. Do these in order; stop at the first failure.

1. `main` contains #259, #265 and — only if merged — the #263 search-sheet refresh; `git log origin/main` recorded
   in the PR. Whether #263 is in decides if the U table runs in step 9.
2. Repo PR raising `CURRENT_PROJECT_VERSION` to 3 in all 16 configurations; `MARKETING_VERSION` stays 1.0;
   no Info.plist hard-codes a build number.
3. On that PR: `make apple-validate`, `make contract`, `make security-validate` all exit 0; CI green; merge.
4. Archive from the merged `main` commit (Release, automatic signing, team `58A7G4U27M`).
5. `./scripts/apple-beta-preflight.sh <archive>.xcarchive` and on the exported IPA: exit 0,
   `CFBundleVersion for App Attest server: 3`, `Release artifact scan: … suspects=0`.
6. `python3 scripts/check-apple-beta-artifact.py --distribution <unzipped IPA>/Payload/MannerPath.app` exits 0 (covers the
   profile, `get-task-allow`, `beta-reports-active`, App Group and App Attest items below). Then confirm by eye
   what it does not check: the `Apple Distribution` signing identity (`codesign -dvv`).
   Signed checks on all four bundles: 1.0 (3), `Apple Distribution` team `58A7G4U27M`, `codesign --verify --strict`,
   no provisioned devices, `get-task-allow` false, `beta-reports-active` true, App Group
   `group.com.kounishiyuuki.MannerPath`; iPhone app `appattest-environment = production`; Info.plist origins
   `https://mannerpath-api-production.happywestyuki.workers.dev` and `https://kounishiyuuki.github.io/MannerPath/`.
7. Production `/v1/config` still reports `reports.available: false` (read-only GET); no secret, D1 or Cloudflare change.
8. Upload; App Store Connect processing finished; export compliance answered; internal group only (no external
   testers, no review submission).
9. On device, record model, iOS/watchOS version, build and time per row, then run in this order:
   L1–L8, U1–U7 (only with #263), D1–D5 regression, D6–D8, the API/cache/offline procedure, P10 remainder, R1, W1–W5b, G2/G3, WG2.
10. Fill the Result column only with what was observed on 1.0 (3); leave the rest empty.

## 9. Build 1.0 (3) device run sheet (P0 first)

Operator steps for the maintainer; nothing here has been run on a device. It orders existing §4 rows, it does not
replace them: record each result in its §4 row as `PASS 1.0 (3)` / `FAIL 1.0 (3)` / `PARTIAL 1.0 (3): … Open: …`.
Before starting write down: iPhone model + iOS, Watch model + watchOS, TestFlight build shown as **1.0 (3)**, local
time, and that the iPhone and Watch are paired. Stay inside published coverage (e.g. 上野・浅草 or 大阪市) unless the
row says otherwise; Kanazawa has no published places. Screenshot every P0 row.

Release-gate mapping: session A → G17; B, C, D → G14 and G15; E, F → Build 3 search regression. All P0 rows pass →
G21 can name 1.0 (3).

**A. Fresh install, first launch, permission, reports (G17).**
1. Delete MannerPath from iPhone and confirm the Watch app is gone too (Watch app → My Watch → Installed apps); remove any MannerPath widgets. Install 1.0 (3) from TestFlight. Do not
   add any widget yet.
2. Launch → eligibility notice in Japanese; tap 「確認しました」 → Nearby (**P1**, **AI1**: no crash).
3. Before tapping anything, confirm no location prompt appeared. Tap 「現在地を使用」 → prompt; choose *While Using*
   → 「近くの場所の情報を更新しました。」 and places (**P4**).
4. Open a place detail → 「現在、報告機能を利用できません。」, no 「この場所の情報を報告」 button, and no 「喫煙場所を追加」 on Nearby (**R1**; the same checks as `testReleaseBuildReadsProductionDataWithReportsUnavailable`). The
   "no App Attest request" half of R1 is not observable on a device (App Privacy Report lists hosts, and reports and
   reads share one host); it is covered only by unit tests (`unavailableConfigDisablesSubmission`, `AppAttestReportTests`). Record
   R1 as `PARTIAL 1.0 (3): unavailable text seen. Open: none observable on device` if that is all you saw.

**B. App Group: iPhone writes → widget reads (G14, G2/S1–S2, G3/G3b).**
1. After A3, with places loaded, note the **first unfiltered** row: name, distance, verification text.
2. Add the small and medium Home Screen widgets. Expect the same place, distance and verification text (**G2**).
3. If the first place is approximate or of unknown precision, the widget says so (**G3/G3b**); otherwise record G3
   as not exercised.
4. A widget still showing "unavailable" after a successful load is an App Group provisioning failure (S2): stop and
   record `FAIL 1.0 (3)`; do not continue to C.

**C. Watch sync (G15, W1–W3, WG2/S3–S4).**
1. W1 is only testable before step A3: if you want it, open the Watch app right after A2 → first-use notice → "open
   iPhone to sync". Otherwise leave W1 empty and redo it on the next clean install.
2. With iPhone Nearby loaded, open the Watch app → the same nearby places and a sync time (**W2**).
3. Add the MannerPath Watch widget/complication → same first place as the Watch app, "From iPhone", verification age
   (**WG2**).
4. Put the iPhone in airplane mode (or out of range), turn Watch Wi-Fi/cellular off, force-quit and reopen the Watch
   app → cached places and filters remain (**W3**).
5. Open an approximate and, if present, an unknown-precision place on the Watch → never shown as exact (**W5b**).

**D. Offline (G17, P8/P9b) and staleness (W5).**
1. iPhone: airplane mode, force-quit, relaunch → cached list with distance, bearing, freshness and an honest refresh
   failure, never 「近くに場所がありません」-style empty state (**P8/P9b**).
2. Airplane mode off → refresh succeeds.
3. W5 needs the Watch away from the iPhone for more than 1 hour: reopen → labelled old, no current distance. Run it
   last or on another day.

**E. Build 3 search (L1–L8, U1–U7), online, inside or outside coverage.**
Run §4 L1, L2, L5 and U1–U3 (P0) first, then L3, L4, L6, U4–U6, and L7/L8/U7 with VoiceOver and the largest text.
Search cancel: L4 (delete the query), L5 (pick while a search is pending), and closing search without picking —
record whether the previous destination stays; no row defines that yet, so note it rather than PASS/FAIL it. Light/Dark: U6; Liquid Glass / Reduce Transparency: U5.

**F. Destination regression (D1–D5, P10, P14).** From the current location search 「上野駅」 → D1–D3; open a place →
P10 remainder and D4; 「経路」/directions → P14 (Apple Maps opens at the spot); D5 from a distant location.

**G. Known automated failure to check on device (2026-10-15).** `scripts/run-iphone-ui-tests.sh` on `main`
`069a4af` (same app code as 1.0 (3)) fails `B_OnlineUITests/testMapPinOpensDetail` twice in a row at
`MannerPathUITests.swift:285`: after pin → summary → 「場所の詳細を見る」 → back, the summary's 「選択を解除」 button sits at
the sheet's top edge under the navigation bar, the tap lands on the bar and the selection stays. On the device: tap a
pin, open details, go back, tap 「選択を解除」 once. Record whether the selection clears on the first tap, and whether
the button is fully visible without scrolling. A miss is a usability defect for Lane 2 (search sheet), not a data
problem.

Stop rule: any P0 `FAIL` on 1.0 (3) blocks G21 for this build; record it and report before any rebuild (a rebuild
needs a new build number, Lane 3).

## 10. Release-candidate automated regression

Automated evidence is Simulator/unit evidence only. It never fills a §4 Result cell and never replaces a device row.

### P0 ↔ test map

| P0 (gate) | Device rows | Automated cover | Not covered by automation |
| --- | --- | --- | --- |
| First launch (G17) | P1, AI1 | UI `A_FirstLaunchUITests` (runner phase first-launch) | Signed-build launch on the paid team (AI1) |
| Location permission (G17) | P4, P5 | UI `F_LocationNotDeterminedUITests`, `E_LocationDeniedUITests`; unit `NearbyLocationModelTests` | Real system prompt and Settings round trip |
| List → detail (G17 via P10) | P10 | UI `B_OnlineUITests` (`testListRowOpensDetailWithKeySections`, `testMapPinOpensDetail` — passes on main with #282, which 1.0 (3) does not contain: §9 G) | Production data on device |
| Directions (P14) | P14 | UI `testExactPlaceDirectionsHandOffToMaps` (visual audit) | Apple Maps actually opening |
| Offline cache (G17) | P8/P9b, P9c | UI `C_OfflineWithCacheUITests`, `D_CleanOfflineUITests`; unit `NearbyPersistenceE2ETests`, `TileSyncTests` | Airplane mode with a signed build |
| Reports unavailable (G16/G17) | R1 | unit `AppAttestReportTests` (`unavailableConfigDisablesSubmission`, no unattested fallback); UI `I_ProductionAPIUITests` (outside runner) | Device screen of the submitted build |
| Destination search (Build 3) | D1–D8, L1–L8 | unit `RouteSearchTests` (merge, route states, live search); UI `testDestinationSuggestionsAppearWhileTyping`, `testDestinationSearchCanBeOperated` (runner), `J_`/`K_`/`L_` production classes (outside runner) | Real MapKit from Kanazawa, keyboard timing |
| Search sheet (#263) | U1–U7 | UI `NativeSearchSheetUITests` (outside runner) | Liquid Glass/Reduce Transparency rendering on device |
| App Group widget (G14) | G2, G3, WG2 | unit `NearbyGlanceTests` (glance content); signed preflight checks the entitlement | **Any** shared-container read on device: only the device rows prove it |
| Watch (G15) | W1–W5b | unit `MannerPathWatch Watch AppTests` (in `make apple-validate`), `WatchSyncTests` | WatchConnectivity transfer between paired devices |

### UI test classes outside the runner

`scripts/run-iphone-ui-tests.sh` runs only the local-Worker phases. These classes need the internet, production or
manual Simulator settings and are run separately; `scripts/test-ui-test-inventory.py` (in `make contract`) fails when a
UI test class is in neither the runner nor this table.

| Class | Needs | How to run |
| --- | --- | --- |
| `H_PublicSiteLinksUITests` | Release build, internet | `docs/PUBLIC_SITE.md` |
| `I_ProductionAPIUITests` | Release build, production API, Taito location | `MannerPathUITests` scheme, `-configuration Release`, `simctl location <sim> set 35.7118,139.7775`, `-only-testing:MannerPathUITests/I_ProductionAPIUITests` (class comment; `docs/RELEASE_CHECKLIST.md` §2) |
| `J_ProductionDestinationUITests` | Production API, live MapKit | as I, `-only-testing:MannerPathUITests/J_ProductionDestinationUITests` |
| `K_DeniedProductionDestinationUITests` | Production API, location revoked | as J, after `simctl privacy revoke location` |
| `L_ProductionDestinationLargeTextUITests` | Production API, AX5 text | as J, after `simctl ui content_size accessibility-extra-extra-extra-large` |
| `M_MapFirstAccessibilityUITests` | Production API; Reduce Motion/Transparency, Increase Contrast set on the Simulator | as I, settings changed outside the app |
| `NativeSearchSheetUITests` | Live MapKit, public data | `docs/DESIGN.md` "focused visual run" |
| `StoreScreenshotCaptureUITests` | Store screenshot capture, not a regression gate | `docs/release/store-screenshots/README.md` |
| `StoreWatchCaptureUITests` | Watch store screenshot capture, not a regression gate | `docs/release/store-screenshots/README.md` |
| `MannerPathWatch_Watch_AppUITests` | Watch Simulator, Debug hooks | `MannerPathWatch Watch App` scheme; not a gate (`scripts/validate-apple.sh`) |

### Run order for a release candidate

One Simulator workload at a time: the runner, `make apple-validate` and the classes above each boot or reuse
Simulators, and running them together has stalled launchd/System App startup (#263).

1. `make contract`, `make security-validate`.
2. `make apple-validate` (iOS unit + Watch unit, Watch build, Release origin check).
3. `scripts/run-iphone-ui-tests.sh` — all phases must pass; a failing phase blocks the candidate (do not rerun until
   green and call it flaky without a cause).
4. The outside-runner classes above that touch the change, with Release/production as each requires.
5. Signed archive → `apple-beta-preflight.sh` and `check-apple-beta-artifact.py --distribution` (§8).
6. Device run sheet §9.

### Known instability factors

| Factor | Effect | Mitigation in place |
| --- | --- | --- |
| Concurrent Simulator workloads | launchd/System App start stalls (#263); on 2026-10-15 a run overlapping another lane's xcodebuild failed 4 tests that all passed alone | Run sequentially; `run-iphone-ui-tests.sh` exits 3 while another `xcodebuild … test` is active |
| Simulator location stops updating on a long-booted device | Nearby waits forever | Runner re-applies the location per phase |
| Workers cache serving tiles from an earlier phase | Stale fixture data (#265) | Runner clears the copied cache |
| Taps at the home-indicator edge or under the sheet's navigation bar | Synthesized tap swallowed | Tests move targets clear of the edge; #282 keeps the clear-selection control off the bar after detail navigation |
| Live MapKit / production network (J–M, NativeSearchSheet) | Results vary by time and network | Kept outside the gate runner |
| Hung `xcodebuild` | Run never ends | Runner `bounded` 1800 s per phase |
