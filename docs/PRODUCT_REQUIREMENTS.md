# Product Requirements — MannerPath

Status: **Product completion baseline v2 — nationwide**

## 1. Product statement

MannerPath helps adult users find a nearby place where smoking is permitted, with emphasis on speed, current usability and reliable navigation. Valid locations include official/designated smoking areas, public and facility smoking rooms, outdoor ashtrays and smoking points, station/airport/commercial-facility smoking rooms, convenience-store side ashtrays, tobacco-shop smoking spaces, cafés/kissaten/restaurants where smoking is permitted, customer-only and facility-user-only areas, time-limited places and other explicit smoking-permitted spaces.

MannerPath is **coverage-first with explicit confidence** (ADR-0012): it aims to find as many permitted places as possible and to say, for each one, how far it can be trusted — who confirmed it exists, how exact the pin is, how recently it was reviewed and who may use it. False confidence is forbidden; lower-confidence places are not.

The product is positioned as a compliance/navigation utility, not a tobacco-consumption product.

## 2. Primary jobs to be done

### J1 — Find somewhere usable now

> I am outside and need to quickly find the nearest location where smoking is permitted under my conditions.

Success: the user can reach a valid top result with minimal interaction from iPhone or Apple Watch.

### J2 — Find somewhere along my route

> I am walking to a destination and want a permitted smoking location that requires little detour.

Success: online route mode ranks by incremental detour, not only radius distance.

### J3 — Search with constraints

Users can filter by known attributes such as:

- paper cigarette support;
- heated-tobacco support;
- spot type;
- public access vs customer/facility-only access;
- indoor/outdoor/covered;
- open now, only when opening-hours data is known;
- maximum distance / maximum detour;
- verified recently / confidence threshold;
- quick scope: すべて (default) / 誰でも使える / 確認済みのみ (excludes single unconfirmed reports).

The default is coverage: every usable listing, lower-confidence ones included, is searchable unless the user narrows
the scope. Unknown values remain unknown and are not silently treated as allowed.

## 3. Supported spot types

- `designatedOutdoorArea`
- `publicSmokingRoom`
- `facilitySmokingRoom`
- `ashtray`
- `smokingPermittedVenue` — a café, kissaten, restaurant or shop where smoking is permitted, on explicit evidence
- `unknown` — the source does not state the physical type (for example the Taito ward list); never guessed from a name (ADR-0006, Issue #12 amendment)

Refinements (ADR-0012), never replacements: `spotSubtype` `smokingCorner` (喫煙コーナー) and
`tobaccoShopSmokingSpace` (たばこ店の喫煙スペース).

Spot type describes the physical location only. Whether it is confirmed is a separate verification/evidence axis (ADR-0006).

Host context is separate from spot type:

- `municipality`
- `station`
- `airport`
- `commercialBuilding`
- `convenienceStore`
- `tobaccoShop`
- `restaurantOrCafe`
- `other`

A convenience store becomes a result only when the ashtray/smoking permission is evidenced — by an approved source, or
by a moderated community report that explicitly states the ashtray (then labelled 「利用者報告・未確認」until
independently confirmed). A host never creates a published spot by itself (publication gate, ADR-0006/0012).

Access: `public`, `customerOnly` (店舗利用者のみ), `facilityOnly` (施設利用者のみ), `unknown`, with `accessDetail`
`ticketedUsersOnly` (チケット・入場者のみ). Staff-only or private places are not public search results.

Evidence classes shown to users (ADR-0012): 公式確認済み (`official`), 運営者確認済み (`operator`), 利用者確認済み
(`communityVerified`), 利用者報告・未確認 (`communityReported`). A pin that is not the publisher's own point says so
(「位置は住所から推定」「位置は利用者のピン」). Labels are plain and calm: no red warnings for lower-confidence places.

Approximate locations (ADR-0017, implemented): a place whose existence is evidenced inside a park,
station, facility or building but whose own point is unknown is shown at a reviewed area anchor and is visibly
approximate — list 「位置は○○内の目安です」, detail 「喫煙場所はこの施設/公園内にあることが確認されています。正確な位置は
未確認のため、ピンは目安です。」, navigation 「この付近へ案内」 (「この場所へ案内」 only for a known exact point; unknown, unrecognised or missing precision also reads 「この付近へ案内」), distance 「約○m」 where useful,
and the same meaning in VoiceOver, widgets and Watch. A missing exact point alone never hides an evidenced place.

Tobacco support and similar attributes are tri-state: `yes | no | unknown`. Access type includes `unknown`.

## 4. iPhone v1 requirements

### Must

- request current location using Core Location;
- display nearby spots on a MapKit map;
- display a ranked nearby list;
- show distance and data confidence/freshness;
- filters for spot type and tobacco type;
- spot detail with access notes, hours when known, source attribution and last verification;
- online pedestrian route preview to selected spot;
- open system Maps navigation as fallback/hand-off;
- local caching of spot data;
- offline nearest search using cached data;
- submit “exists / missing / changed” reports, after the app shows the report terms and the user
  explicitly agrees to their current version (ADR-0007 amendment 2026-09-30; the terms are a draft
  awaiting legal approval, Issue #124);
- places backed only by reviewed user reports are labelled as such, never as official listings; a single report reads
  「利用者報告・未確認」 and corroborated reports 「利用者確認済み」, on the list row, map pin and detail page;
- new-spot reports carry a structured claim: from v1.1 (10) the kind of place (an existing category; "not sure" is not
  accepted) and a name that identifies the place (a shop/facility name, or an informal description when there is no
  official name) are both required, in the app and in the API; access, host, indoor/outdoor, tobacco support and hours
  note stay optional. Existing-spot reports do not get these requirements. Names and hours notes are reviewer-only, never
  published as entered, and minimized after 90 days;
- an "Add a smoking place" entry on the Nearby screen (toolbar, and the empty state) that starts the pin-first
  new-spot report in three steps — location (centre-pin map, with listed places within 50 m shown as "Is it one of
  these?"), details (required name and kind, optional details folded), review/terms/send (ADR-0013);
- on every place: "It was here" — a one-tap confirmation that sends no free text, date or location — and "Something
  is different" with structured findings (not found, removed, location, type, access, hours, tobacco, prohibited);
- the detail page states how far the place is confirmed in plain words (officially confirmed / confirmed by N users,
  last confirmed month / reported by one user, no one else yet / not confirmed for a while);
- a light, dismissible "places nearby waiting for confirmation" block in Nearby — no push, no streaks, no rewards;
- after submitting: "Thanks for your report. It may be reflected after review" — never a promise of listing;
- no account required to browse/search.

### Should

Deferred to v1.1 or later (2026-11-02): Issue #147 adds an iPhone-only, default-off photo evidence foundation (ADR-0016): optional in-memory
preview/removal, upload state and explicit attachment retry after report acceptance. Current terms do
not approve photo intake and #124 still gates publication. Photos never supply EXIF-derived coordinates
or establish permission to smoke, and the ordinary report flow remains unchanged with the feature off.

- destination search and route-detour ranking;
- selecting a destination loads only that area's published tiles and ranks its spots from the destination;
  clearing it restores device-location discovery. MapKit results are ephemeral search coordinates, never spots.
  Walking-route origins remain the device location; destination browsing is not sent to Watch/widgets as nearby data.
- favorites/recent spots stored locally;
- cached region management;
- explicit offline state UI.

### Not v1

- full offline pedestrian routing engine;
- social feed;
- tobacco product/brand information;
- purchases;
- background continuous location tracking;
- ads from tobacco/nicotine companies.

## 5. Apple Watch v1 requirements

### Must

- open directly to nearby usable spots;
- show top 3 results with distance and spot type (plus the access condition when it restricts use);
- show freshness/confidence indicator, and the evidence label for every non-official place;
- quick filters based on saved iPhone preferences;
- start navigation/handoff with as few taps as practical;
- use cached spot snapshot when network/iPhone is unavailable;
- offline distance + bearing to selected spot;
- no report form on Watch: a place's detail says that confirmations are sent from iPhone (ADR-0013; App Attest, terms
  and the review notice live on iPhone).

### Should

- complication/widget entry point via WidgetKit/App Intents;
- haptic feedback for high-level navigation state where technically appropriate;
- independent current-location lookup.

### Not v1

- Watch as a full map-browsing replacement for iPhone;
- custom offline turn-by-turn routing.

## 6. Ranking contract

Ranking must first remove hard-invalid results, then score remaining candidates.

Hard filters may include:

- explicitly unsupported tobacco type;
- explicitly closed at the current time;
- inaccessible spot type under the selected access preference;
- lifecycle `removed` or `temporarilyClosed`.

Staleness is not a status. It is freshness computed on device from `lastVerifiedAt` and affects score and display; a user may choose a "verified recently" filter. `unknown` values are never hard-filtered as incompatible unless the user explicitly requires `yes`.

Base score inputs:

1. walking ETA/detour when an online route is available;
2. otherwise straight-line distance;
3. evidence quality (stable, from the server);
4. verification freshness (computed on device from `lastVerifiedAt`);
5. access convenience;
6. user preferences.

Distance must never override an explicit incompatibility.

Ranking and confidence algorithms are versioned (ADR-0006). The current rule is `nearby-ranking.v2` (ADR-0012):
straight-line distance multiplied by named factors — community verified 1.1, single report or unrecognised evidence
1.3, stale 1.2, customer/facility-only 1.1 — ties by distance, then ID. The combined factor stays under 2×, so an
official place is never ranked first merely for being official when a usable place is much closer.

## 7. Offline behavior

v1 guarantees **offline spot discovery**, not full offline routing.

With cached data and a usable device location, users can see:

- nearby spots;
- straight-line distance;
- bearing;
- spot metadata cached previously;
- last-known verification information.

The app must visibly distinguish route unavailable from spot unavailable.

## 8. Privacy

- default location permission: `When In Use`;
- precise location is requested because short-distance spot discovery requires it;
- backend should receive tile/cell IDs rather than raw precise coordinates for routine sync where possible;
- no server-side location history in v1;
- browse/search requires no account.

## 9. Release/compliance constraints

- Japanese users must receive an age/eligibility notice appropriate to local tobacco law before normal use.
- Product copy should use “喫煙可能場所”, “指定喫煙所”, “灰皿設置場所”, “案内” and similar neutral terms.
- Avoid celebratory language such as rewards, streaks, “一服しよう”, or consumption encouragement.
- App Review notes must clearly describe the compliance/navigation purpose and absence of tobacco sales/promotion.

## 10. Geography and nationwide completion requirement

A bounded, reviewable geography may be used during development and source onboarding, but **MannerPath is not product-complete while its real-data coverage is limited to one municipality or one launch region**.

The product target is practical nationwide discovery in Japan.

**v1 release policy (maintainer decision, 2026-10-03).** The App Store release is gated on behavior and evidence
integrity, not on reaching a coverage number:

- search, sync and every UI surface work correctly at any point in Japan;
- a place or region without data shows an honest empty / coverage state; nothing is fabricated, and lack of data never
  authorizes invention or host-based inference;
- every published spot carries approved, reviewed evidence (the integrity gates in `NATIONWIDE_DATA_STRATEGY.md` §6:
  evidence class, confidence never overstated, zero unresolved conflicts, zero unreviewed sources, freshness and
  unknowns reported);
- having at least one spot in each of the 47 prefectures is **not** a release blocker;
- as much lawful, approved data as possible is imported before and after release;
- coverage is measured continuously — spot count, prefectures, prefectural capitals and ordinance-designated cities,
  major stations, population/usage-weighted coverage — as targets that drive improvement after release, never as a
  reason to fabricate or to hide a gap.

**v1.0 scope (maintainer decision, 2026-10-15; supersedes the "nationwide data first" sequencing).** v1.0 ships to
the App Store with **limited covered areas** — the regions the production corpus actually publishes — instead of
waiting for nationwide data:

- free, Japan storefront only;
- **amended 2026-11-02 (supersedes 2026-10-22 photo P0 and blanket suspension):** v1.0 includes new-place
  proposals without photos: confirmed pin → duplicate check → type/conditions/free text → approved terms/consent →
  attested send → pending operator review. No photo selection/upload/retry in v1.0; photo functionality will be reconsidered for v1.1 or later, without a release commitment.
  Submission never auto-publishes. Source/rights/precision/quality gates and #124 report terms approval remain.
  Main's existing client and review/export photo requirements need Lane1/3 implementation; this scope change enables no runtime.
  Current submission material: [text-only v1.0](release/submission-v1/text-reports/README.md);
- no waiting on external data-provider replies (e.g. モクログ); nationwide data work continues after release;
- store copy, screenshots and Review Notes name the covered areas and the location-precision limits, and never
  suggest a spot can be found anywhere in Japan;
- the behavior and integrity gates above are unchanged; the single submission checklist is
  [`V1_APP_STORE_RELEASE_GATE.md`](V1_APP_STORE_RELEASE_GATE.md), and nothing is submitted while it lists an open P0.

Nationwide rollout is a data-quality programme, not an import-volume milestone: coverage keeps improving after v1
(N1 → N2 → N3 remain the rollout stages), and a single-region beta is still not the product.

## 11. Product UI and Apple-platform quality requirement

The finished product must use a coherent, current Apple-platform UI across iPhone, Apple Watch and widgets.

Requirements:

- prefer standard SwiftUI navigation, toolbar, search, sheet, button, list, scroll and widget components;
- adopt the current system Liquid Glass appearance through standard controls where the SDK provides it;
- use custom glass effects only when a standard component cannot express the required control; decorative glass must not reduce map/data readability;
- preserve clear separation between content and navigation/control chrome;
- support light/dark appearance, Dynamic Type, VoiceOver, Reduce Motion and Reduce Transparency;
- keep Japanese copy readable at accessibility sizes and keep user-facing terminology neutral and compliance-oriented;
- Watch and Widget surfaces follow their platform interaction model rather than duplicating the iPhone layout.

Visual completion means the primary flows are coherent and usable in loaded, empty, error, offline, stale and approximate-location states, not merely that a Liquid Glass effect is present.

## 12. Product completion and release sequencing

The implementation order is intentional:

1. complete nationwide-capable data architecture and source onboarding;
2. pass the v1 release gate (§10: nationwide behavior, honest empty states, evidence integrity); coverage targets keep
   improving and are not release blockers;
3. finish functional product behavior across iPhone, Watch and widgets;
4. finish the Apple-platform UI/accessibility pass;
5. only then perform the paid Apple Developer Program signing/provisioning gate, App Groups/App Attest device verification, physical-device E2E, TestFlight and App Store release work.

Apple Developer Program membership is therefore a **final release dependency**, not a prerequisite for continuing product/data/UI implementation. Capabilities or security requirements must never be removed merely to make a Personal Team build succeed.
