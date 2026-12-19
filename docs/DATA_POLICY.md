# Data Source and Licensing Policy

## Source priority

1. Municipal / government open data and official public facility lists whose original reuse terms have been reviewed.
2. Other official facility/operator information with compatible, reviewed usage terms — or, under ADR-0018 (D-R), a
   first-party official page used as **factReference** evidence: only normalized facts (name, existence, area wording,
   access, URL, checked date, provenance, an independently sourced approximate anchor) are stored; no text, image,
   floor map, screenshot or logo. Terms that prohibit using the information, acquiring data or building a database
   fail closed. Downloadable datasets still need resource-level rights review. Not a legal clearance.
3. OpenStreetMap **only if a dedicated ODbL architecture/legal ADR explicitly approves production publication**.
4. Reviewed user-verification/community evidence under the publication workflow — visible at two labelled stages,
   `communityReported` and `communityVerified` (ADR-0012), once the community rights gate (Issue #124) is granted.

Priority orders evidence, it is not a publication filter: coverage comes first and every published spot states which
kind of evidence it rests on (ADR-0012). No single source is assumed complete. A catalog entry, search-result snippet or third-party description of a license is not sufficient to approve a source; the publisher's applicable original terms must be reviewed.

Nationwide coverage does not weaken the evidence gate. A host POI, business category, convenience-store presence or geographic guess never creates a smoking spot.

## Community evidence photos (#147)

ADR-0016 permits a disabled technical foundation, not production collection or publication. Current
accepted terms do not cover photo processing; an explicit reviewed photo-consent version is required
before intake. #124 remains the independent publication gate and is not approved by this work.
Photos are private moderation attachments; no photo, storage key or hash enters public tiles, canonical
spot publication or community promotion artifacts. An approved photo is one advisory strength signal;
ash disposal equipment is not permission to smoke, and a photograph alone cannot establish that right.

Only a freshly re-encoded, validated derivative is persisted. Original metadata is not retained:
EXIF GPS, device and capture timestamps are removed, never used as a spot coordinate, copied into D1,
returned through the API, logged or retained as object metadata. Raw uploads last only for the request.
Visible faces, plates and unintended surroundings require private review/rejection; metadata stripping
does not claim to anonymize pixels. Every photo shares its report's original 90-day ceiling regardless
of moderation, with deletion on parent erase/redaction, rejection and abandoned upload cleanup. Storage
deletion failures retain retryable work rather than losing object references. No permanent image retention.

## Apple Maps data

MapKit/Apple Maps is used for presentation, destination search and routing. Apple Maps POI/search output is not bulk-harvested or used to construct the canonical MannerPath spot database.

## OpenStreetMap

Relevant tags can include:

- `amenity=smoking_area`
- `smoking=*`
- `ashtray=*`
- `waste=cigarettes`
- `opening_hours=*`
- `shelter=*`
- `bench=*`
- `ventilation=*`

Do not treat an `ashtray` tag attached to an arbitrary feature as automatic legal permission to smoke.

Public Overpass endpoints are ingestion sources, not production client APIs.

The importer architecture may support OSM. **Production publication of OSM-derived canonical records remains blocked** until a dedicated ADR reviews ODbL attribution, database-combination, redistribution/share-alike and API/tile-distribution obligations and explicitly chooses an architecture. Nationwide coverage pressure by itself is not permission to unblock OSM. This document makes no legal conclusion on that question.

ADR-0010 is that ADR. Its outcome: legal review is required before adoption; until then OSM is reference-only (no OSM value stored, published or used to attenuate an official claim); merging OSM into the canonical database is rejected; if adopted, only an isolated OSM-derived database is acceptable. Only `amenity=smoking_area` or a dedicated smoking place counts as existence evidence; `smoking=*` on a venue describes that venue's policy and is not a smoking spot.

## Source registry

Every source is registered in `docs/SOURCES.md` before its data is published. License fields that have not been reviewed are marked `unreviewed`; an unreviewed source is not published.

## Convenience-store ashtrays

A convenience store POI alone is never enough.

A store is surfaced as a smoking result only when there is evidence of an ashtray/permitted smoking location from an approved source or sufficiently trusted verification workflow. This is enforced by the publication gate in ADR-0006.

Under ADR-0012 that trusted workflow includes a single moderated community report that explicitly states the smoking
place (for example `spotType: ashtray`, `hostType: convenienceStore`): it can become a `communityReported` listing,
labelled 「利用者報告・未確認」, and `communityVerified` after an independent confirmation. The store remains the
**host**; it is never the evidence. The same holds for cafés and restaurants: a report that smoking is permitted
there can create a `smokingPermittedVenue` listing, a café's existence cannot.

ADR-0013 adds the collection side: structured existing-spot findings (`notFound`, `removed`, `typeChanged`, corrections)
and on-site confirmations. A finding is evidence for review, never an edit; one negative report never removes a place,
and a corroborated absence hold needs the same community rights (Issue #124) as publication. Seed areas and coverage
gaps are collection priorities, never smoking-place data, and are never published as spots. Future venue/operator
self-submissions will arrive as their own operator source, distinguishable from community reports by provenance.

## Contradicting official publications

A publisher may publish the same facts twice — an open-data release and an ordinary web page, say —
and the two may disagree. When a second publication from the same authority contradicts or adds a
qualifier to data MannerPath publishes, the contradiction is resolved **conservatively and
subtractively**: MannerPath withdraws the affected claim (hours become unknown, or the spot is
withheld from publication) rather than adopting the other publication's values.

This holds regardless of the second publication's license. Where no reviewed reuse permission has
been found for it, this is also the *only* use this project makes of it: MannerPath does not
redistribute its content, and treats it solely as a reviewed conflict reference under the
conservative default above. That is an engineering policy, not a legal conclusion about the
publication's terms. A second publication becomes a *source* of values only by the ordinary route —
a reviewed entry in `docs/SOURCES.md` with its license established.

Every such withdrawal is explicit and reviewable, and is recorded separately from the source's own
field provenance so that neither is misrepresented as the other: a dated attestation naming what was
observed and the exact source release it was reviewed against, and a field attenuation row on the
canonical record (ADR-0006). The source's provenance row keeps describing what the source stated.

### When a factReference page loses the fact (ADR-0018 §5)

A factReference spot exists only as long as its page lists it. Source health re-checks the page's reviewed fact range
but stays advisory and never edits data. When a **live** report shows the range gone (`pageFactScopeMissing`) or the
page gone (`resourceMissing`, HTTP 404/410), a maintainer holds every spot of that source with
`npm run source:hold -- hold --source=<id> --report=<file> --by=<name>`: an append-only `spot_evidence_holds` row
(migration 0033) citing the report's SHA-256 and date, which unpublishes the spot and keeps it out of every republish.
A changed page (`contentChanged`), a transient outage (5xx, timeout) or an offline replay is never a hold reason; it is
re-reviewed instead, so a flaky site cannot unpublish spots in bulk. The hold is cleared only by an explicit review
(`clear --basis=factsReReviewed|healthFalsePositive`); the row and its clear stay as history. Holds stay in the origin
database and never travel in a promotion bundle; a held spot is simply not published.

## Confidence

Confidence is never one opaque score. ADR-0012 publishes separate axes, each a named fact:

| Axis | Values | Computed |
| --- | --- | --- |
| Existence evidence | `official`, `operator`, `communityVerified`, `communityReported` | server (`verification.existence`) |
| Location precision | `publisherPoint`, `reviewedDerived`, `communityPinned`, `areaApproximate` (ADR-0017, with `locationArea`; ADR-0018 `scope`), `unknown` | server (`verification.locationPrecision`) |
| Freshness | `fresh` ≤ 365 d, `aging` ≤ 730 d, `stale`, `unknown` (`freshness.v1`) | client, from `lastVerifiedAt` or `lastReviewedMonth` |
| Access | `accessType` + `accessDetail` | server |
| Spot type | `spotType` + `spotSubtype`, and `hostType` | server |

`lastVerifiedAt` stays the evidence observation time, never import/fetch time (ADR-0006). A community spot has no
observation date (a report's own date is personal, ADR-0007); its freshness uses the non-personal month in which a
reviewer applied its evidence.

Evidence order for ranking and for "confirmed only" filtering: official ≈ operator > community verified > community
reported. OSM is not in this order: it stays reference-only (ADR-0010).

Rules:

- A lower tier may be shown; it may never be labelled as a higher one.
- Stale is a label, not a removal. Only removal/negative evidence through the review and hold workflow withdraws a spot.
- One negative report never deletes a spot; `prohibited` needs two independent submitters for a reviewed hold.
- The UI exposes the tier on every list row, map pin and detail page in plain words, without alarming styling.

## Coordinates and approximate locations (ADR-0017)

Existence and location are separate. Missing exact smoking-point coordinates alone never reject a spot that has
accepted smoking-place existence evidence: with a reviewed, reusable area/host anchor (park, station, facility,
airport, commercial building) it may publish as `areaApproximate` and must be shown as approximate. The anchor needs
provenance and reuse review. Host existence alone is never evidence. Never used as a canonical coordinate: Google/Apple
POI points, OSM values (ADR-0010), coordinates read from map screenshots, arbitrary manual pins, or a centroid/host
centre labelled as an exact or publisher point. Address geocoding remains governed by ADR-0011 (Proposed).
Anchor policy v1 (`area-anchor-policy.v1`, migration 0030) accepts only an anchor stated by the same publication (the
same release file) as the existence evidence (`reuse_basis = sameReviewedPublication`), so the tile's existing
attribution covers it, and only through an exact-point evidence upgrade can a spot leave `areaApproximate`; each anchor
records its publication (release digest, header, row values and mapping version; the point is re-read from the raw
record through the source's reviewed area-point columns, never through columns the anchor names), reference, review and
policy version. An anchored spot's location
provenance and coordinate are always exactly its latest location authority (anchor, reviewed exact upgrade, later
reviewed ADR-0009 relocation or reviewed continuity), all append-only; an upgrade needs a current comparison. The
quality check `area-anchor-never-exact` fails if any published spot's label differs from its location state (ADR-0017).

Third-party services (Google Maps, Apple Maps, OSM, blogs, other apps, social posts) may be used as discovery leads
even where their terms forbid reuse; discovery is not provenance and nothing is copied from them into the canonical
database. A bounded search that finds nothing is recorded in `docs/research/`; "not found" does not mean "does not exist".

## Nationwide source onboarding

Nationwide expansion follows the same publication invariant as the first municipal source:

- discovery creates a candidate, not an approved source;
- review records the publisher, original terms, attribution, geographic scope, completeness and update behavior;
- every fetched release is fingerprinted and immutable;
- source-specific parsing maps into a normalized observation layer before canonical resolution;
- disappearance can imply removal only for a source explicitly reviewed as complete for that scope;
- ambiguous matches, large coordinate moves, schema changes and material record-count drops are review events rather than silent automatic publication;
- cross-source conflicts weaken or hold claims unless a reviewed evidence rule clearly resolves them;
- user reports do not publish directly.

The nationwide architecture and quantitative release gate are defined in `docs/NATIONWIDE_DATA_STRATEGY.md`.

## Batched source approval (ADR-0022, 2026-12-13)

The 2026-10-24 freeze on data additions is lifted. Rights are still reviewed **per source**; approval is batched:

1. For each candidate source, one row records publisher, original terms/licence, attribution text, scope, update
   behaviour and the evidence type (official listing, factReference, operator page). Any unclear reuse right keeps
   that source out of the batch — uncertainty about *place facts* is shown, uncertainty about *rights* is not published.
2. The maintainer approves the batch once (one record listing every source row), not each source or spot separately.
3. Ingestion then runs the existing automated validation and publication gate (ADR-0006) without new manual steps.

Restaurants, hotels, commercial facilities, stations and similar hosts are actively in scope **when a reviewed source
states a smoking place/ashtray there**; the host's existence is never evidence (see Convenience-store ashtrays).
Unknown usage conditions, opening hours, tobacco types or exact position are published as unknown/approximate
(ADR-0012, ADR-0017) — never inferred and never a reason on their own to drop an evidenced place.
