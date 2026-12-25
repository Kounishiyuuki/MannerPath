// ID-preserving input for a v4 promotion that adds reviewed sources (V1_TOKYO_RELEASE_PLAN §4 option a).
// Local files only: no Wrangler, credentials, network or remote write path.
//
// The live DATA database is a promoted v4 GREEN, which is sealed ("promoted state is immutable"), so a copy of
// it cannot simply be extended. Instead this rebuilds a fresh local pipeline database from the reviewed
// fixtures and reuses the live spot IDs:
//   1. read the snapshot (a local SQLite copy of a read-only `wrangler d1 export --remote`) without writing it;
//   2. re-ingest every source the snapshot carries from its reviewed fixture, which must be byte-identical
//      to the live release (same content SHA-256), and resolve it with the live ID of each record;
//   3. add the requested new sources with fresh IDs, then publish tiles;
//   4. keep the output only if every live published spot is still published under the same ID, in the same
//      tile, with an identical public tile entry, and every new spot belongs to a new source.
// Any refusal deletes the partial output. The output is the `--database` of `promotion:v4:build`.
// Runbook: docs/release/ID_PRESERVING_PROMOTION_RUNBOOK.md.
import { createHash } from "node:crypto";
import { existsSync, readFileSync, renameSync, rmSync } from "node:fs";
import { resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { isoSeconds, sha256Hex } from "../src/db.ts";
import { ingestRelease } from "../src/pipeline/ingest.ts";
import { observeRelease } from "../src/pipeline/observe.ts";
import { recordReviewedAnchors } from "../src/pipeline/area-anchor.ts";
import { ensureReviewedSource } from "../src/pipeline/registry.ts";
import { resolveFirstRelease } from "../src/pipeline/resolve.ts";
import type { SourceAdapter } from "../src/pipeline/source-adapter.ts";
import { SPOT_ID, newSpotId } from "../src/spot-id.ts";
import { readPublishedTiles } from "../src/tiles/parts.ts";
import { publishTiles } from "../src/tiles/publish.ts";
import { applyMigration, migratedSqlite, migrationFiles, SqliteD1 } from "../test/support/sqlite-d1.ts";
import { COMMUNITY_SOURCE_ID } from "../src/pipeline/community-adapter.ts";
import { importCommunityArtifact } from "../src/pipeline/community-artifact.ts";
import { applyCommunityApplication } from "../src/pipeline/community-reconciliation.ts";
import { type ArchiveRow, type ArchivedLiftedHold, archiveAppliedApplication, archivedArtifactBytes } from "../src/pipeline/community-archive.ts";
import { type OperatorHoldReason, type OperatorLiftBasis, holdCommunitySpot, liftCommunitySpotHold } from "../src/pipeline/operator-hold.ts";
import { TAITO_ADAPTER } from "../src/pipeline/taito-adapter.ts";
import { TAITO_FIXTURE_RELEASE, TAITO_SOURCE_ID } from "../src/pipeline/taito.ts";
import { MINATO_ADAPTER, MINATO_FIXTURE_RELEASE, MINATO_SOURCE_ID } from "../src/pipeline/minato-adapter.ts";
import { KOTO_ADAPTER, KOTO_FIXTURE_RELEASE, KOTO_SOURCE_ID } from "../src/pipeline/koto-adapter.ts";
import { MUSASHINO_ADAPTER, MUSASHINO_FIXTURE_RELEASE, MUSASHINO_SOURCE_ID } from "../src/pipeline/musashino-adapter.ts";
import { OSAKA_ADAPTER, OSAKA_FIXTURE_RELEASE, OSAKA_SOURCE_ID } from "../src/pipeline/osaka-adapter.ts";
import { KYOTO_ADAPTER, KYOTO_FIXTURE_RELEASE, KYOTO_SOURCE_ID } from "../src/pipeline/kyoto-adapter.ts";
import { CHIYODA_ADAPTER, CHIYODA_FIXTURE_RELEASE, CHIYODA_SOURCE_ID } from "../src/pipeline/chiyoda-adapter.ts";
import { CHUO_PARK_ADAPTER, CHUO_PARK_FIXTURE_RELEASE, CHUO_PARK_SOURCE_ID } from "../src/pipeline/chuo-park-adapter.ts";
import { CHUO_PRIVATE_ADAPTER, CHUO_PRIVATE_FIXTURE_RELEASE, CHUO_PRIVATE_SOURCE_ID } from "../src/pipeline/chuo-private-adapter.ts";
import { SHIBUYA_ADAPTER, SHIBUYA_FIXTURE_RELEASE, SHIBUYA_SOURCE_ID } from "../src/pipeline/shibuya-adapter.ts";
import { TOSHIMA_ADAPTER, TOSHIMA_FIXTURE_RELEASE, TOSHIMA_SOURCE_ID } from "../src/pipeline/toshima-adapter.ts";
import { KASSEN_NOMURA_ADAPTER, KASSEN_NOMURA_FIXTURE_RELEASE, KASSEN_NOMURA_SOURCE_ID } from "../src/pipeline/kassen-nomura-adapter.ts";
import { KANAZAWA_ARTVILLAGE_ADAPTER, KANAZAWA_ARTVILLAGE_FIXTURE_RELEASE, KANAZAWA_ARTVILLAGE_SOURCE_ID } from "../src/pipeline/kanazawa-artvillage-adapter.ts";
import { KKR_KANAZAWA_ADAPTER, KKR_KANAZAWA_FIXTURE_RELEASE, KKR_KANAZAWA_SOURCE_ID } from "../src/pipeline/kkr-kanazawa-adapter.ts";
import { HOTEL_SANRAKU_KANAZAWA_ADAPTER, HOTEL_SANRAKU_KANAZAWA_FIXTURE_RELEASE, HOTEL_SANRAKU_KANAZAWA_SOURCE_ID } from "../src/pipeline/hotel-sanraku-kanazawa-adapter.ts";
import { HOTEL_VISTA_KANAZAWA_ADAPTER, HOTEL_VISTA_KANAZAWA_FIXTURE_RELEASE, HOTEL_VISTA_KANAZAWA_SOURCE_ID } from "../src/pipeline/hotel-vista-kanazawa-adapter.ts";
import { MANTEN_KANAZAWA_EKIMAE_ADAPTER, MANTEN_KANAZAWA_EKIMAE_FIXTURE_RELEASE, MANTEN_KANAZAWA_EKIMAE_SOURCE_ID } from "../src/pipeline/manten-kanazawa-ekimae-adapter.ts";
import { ROUTE_INN_KANAZAWA_EKIMAE_ADAPTER, ROUTE_INN_KANAZAWA_EKIMAE_FIXTURE_RELEASE, ROUTE_INN_KANAZAWA_EKIMAE_SOURCE_ID } from "../src/pipeline/route-inn-kanazawa-ekimae-adapter.ts";
import { DORMY_INN_KANAZAWA_ADAPTER, DORMY_INN_KANAZAWA_FIXTURE_RELEASE, DORMY_INN_KANAZAWA_SOURCE_ID } from "../src/pipeline/dormy-inn-kanazawa-adapter.ts";
import { SMILE_HOTEL_KANAZAWA_NISHIGUCHI_ADAPTER, SMILE_HOTEL_KANAZAWA_NISHIGUCHI_FIXTURE_RELEASE, SMILE_HOTEL_KANAZAWA_NISHIGUCHI_SOURCE_ID } from "../src/pipeline/smile-hotel-kanazawa-nishiguchi-adapter.ts";
import { KANAZAWA21_MUSEUM_ADAPTER, KANAZAWA21_MUSEUM_FIXTURE_RELEASE, KANAZAWA21_MUSEUM_SOURCE_ID } from "../src/pipeline/kanazawa21-museum-adapter.ts";

type Release = Parameters<typeof ingestRelease>[3];
export interface ReviewedFixture { adapter: SourceAdapter; release: Release; fixture: string }
const F = "../../data-pipeline/fixtures/";

/** Sources the live corpus may carry, in the order production applied them. Re-ingested, never added. */
export const LIVE_SOURCES: Readonly<Record<string, ReviewedFixture>> = {
  [TAITO_SOURCE_ID]: { adapter: TAITO_ADAPTER, release: TAITO_FIXTURE_RELEASE, fixture: `${F}taito-public-smoking-areas/20260818_koshukitsuenjo.csv` },
  [MINATO_SOURCE_ID]: { adapter: MINATO_ADAPTER, release: MINATO_FIXTURE_RELEASE, fixture: `${F}minato-designated-smoking-areas/minatokushisetsujoho_fukugo.csv` },
  [KOTO_SOURCE_ID]: { adapter: KOTO_ADAPTER, release: KOTO_FIXTURE_RELEASE, fixture: `${F}koto-station-smoking-areas/131083_237_public_smoking_area_station.csv` },
  [MUSASHINO_SOURCE_ID]: { adapter: MUSASHINO_ADAPTER, release: MUSASHINO_FIXTURE_RELEASE, fixture: `${F}musashino-public-smoking-areas/doc.kml` },
  [OSAKA_SOURCE_ID]: { adapter: OSAKA_ADAPTER, release: OSAKA_FIXTURE_RELEASE, fixture: `${F}osaka-designated-smoking-areas/opendata_1012.csv` },
  [KYOTO_SOURCE_ID]: { adapter: KYOTO_ADAPTER, release: KYOTO_FIXTURE_RELEASE, fixture: `${F}kyoto-public-smoking-places/20260903_shisetsu.csv` },
};

/** The reviewed factReference additions (Tokyo, Kanazawa, then the Kanazawa hotels). Listing here is not publication approval. */
export const ADDITIVE_SOURCES: Readonly<Record<string, ReviewedFixture>> = {
  [CHIYODA_SOURCE_ID]: { adapter: CHIYODA_ADAPTER, release: CHIYODA_FIXTURE_RELEASE, fixture: `${F}chiyoda-smoking-places/chiyoda-page-facts.csv` },
  [CHUO_PARK_SOURCE_ID]: { adapter: CHUO_PARK_ADAPTER, release: CHUO_PARK_FIXTURE_RELEASE, fixture: `${F}chuo-park-smoking-places/chuo-park-page-facts.csv` },
  [CHUO_PRIVATE_SOURCE_ID]: { adapter: CHUO_PRIVATE_ADAPTER, release: CHUO_PRIVATE_FIXTURE_RELEASE, fixture: `${F}chuo-private-smoking-places/chuo-private-page-facts.csv` },
  [SHIBUYA_SOURCE_ID]: { adapter: SHIBUYA_ADAPTER, release: SHIBUYA_FIXTURE_RELEASE, fixture: `${F}shibuya-smoking-places/shibuya-page-facts.csv` },
  [TOSHIMA_SOURCE_ID]: { adapter: TOSHIMA_ADAPTER, release: TOSHIMA_FIXTURE_RELEASE, fixture: `${F}toshima-smoking-places/toshima-page-facts.csv` },
  [KASSEN_NOMURA_SOURCE_ID]: { adapter: KASSEN_NOMURA_ADAPTER, release: KASSEN_NOMURA_FIXTURE_RELEASE, fixture: `${F}kassen-nomura-smoking-places/kassen-nomura-page-facts.csv` },
  [KANAZAWA_ARTVILLAGE_SOURCE_ID]: { adapter: KANAZAWA_ARTVILLAGE_ADAPTER, release: KANAZAWA_ARTVILLAGE_FIXTURE_RELEASE, fixture: `${F}kanazawa-artvillage-smoking-places/kanazawa-artvillage-page-facts.csv` },
  [KKR_KANAZAWA_SOURCE_ID]: { adapter: KKR_KANAZAWA_ADAPTER, release: KKR_KANAZAWA_FIXTURE_RELEASE, fixture: `${F}kkr-kanazawa-smoking-places/kkr-kanazawa-page-facts.csv` },
  [HOTEL_SANRAKU_KANAZAWA_SOURCE_ID]: { adapter: HOTEL_SANRAKU_KANAZAWA_ADAPTER, release: HOTEL_SANRAKU_KANAZAWA_FIXTURE_RELEASE, fixture: `${F}hotel-sanraku-kanazawa-smoking-places/hotel-sanraku-kanazawa-page-facts.csv` },
  [HOTEL_VISTA_KANAZAWA_SOURCE_ID]: { adapter: HOTEL_VISTA_KANAZAWA_ADAPTER, release: HOTEL_VISTA_KANAZAWA_FIXTURE_RELEASE, fixture: `${F}hotel-vista-kanazawa-smoking-places/hotel-vista-kanazawa-page-facts.csv` },
  [MANTEN_KANAZAWA_EKIMAE_SOURCE_ID]: { adapter: MANTEN_KANAZAWA_EKIMAE_ADAPTER, release: MANTEN_KANAZAWA_EKIMAE_FIXTURE_RELEASE, fixture: `${F}manten-kanazawa-ekimae-smoking-places/manten-kanazawa-ekimae-page-facts.csv` },
  [ROUTE_INN_KANAZAWA_EKIMAE_SOURCE_ID]: { adapter: ROUTE_INN_KANAZAWA_EKIMAE_ADAPTER, release: ROUTE_INN_KANAZAWA_EKIMAE_FIXTURE_RELEASE, fixture: `${F}route-inn-kanazawa-ekimae-smoking-places/route-inn-kanazawa-ekimae-page-facts.csv` },
  [DORMY_INN_KANAZAWA_SOURCE_ID]: { adapter: DORMY_INN_KANAZAWA_ADAPTER, release: DORMY_INN_KANAZAWA_FIXTURE_RELEASE, fixture: `${F}dormy-inn-kanazawa-smoking-places/dormy-inn-kanazawa-page-facts.csv` },
  [SMILE_HOTEL_KANAZAWA_NISHIGUCHI_SOURCE_ID]: { adapter: SMILE_HOTEL_KANAZAWA_NISHIGUCHI_ADAPTER, release: SMILE_HOTEL_KANAZAWA_NISHIGUCHI_FIXTURE_RELEASE, fixture: `${F}smile-hotel-kanazawa-nishiguchi-smoking-places/smile-hotel-kanazawa-nishiguchi-page-facts.csv` },
  [KANAZAWA21_MUSEUM_SOURCE_ID]: { adapter: KANAZAWA21_MUSEUM_ADAPTER, release: KANAZAWA21_MUSEUM_FIXTURE_RELEASE, fixture: `${F}kanazawa21-museum-smoking-places/kanazawa21-museum-page-facts.csv` },
};

/** Bookkeeping that `wrangler d1 export` and SQLite may add; never canonical. */
const IGNORED_TABLE = /^(sqlite_|_cf_|d1_migrations$)/;
/** New spots this close to a live published spot are refused as possible duplicates. */
export const DUPLICATE_RADIUS_M = 25;

function refuse(message: string): never { throw new Error(`id-preserving promotion refused: ${message}`); }

function schemaOf(db: DatabaseSync): string[] {
  return (db.prepare("SELECT type, name, tbl_name, sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type, name").all() as Record<string, string>[])
    .filter(r => !IGNORED_TABLE.test(r.tbl_name))
    // `wrangler d1 export` drops `--` comments from stored DDL; comments carry no schema, so neither side keeps them.
    .map(r => `${r.type}\t${r.name}\t${r.sql.replace(/--[^\n]*/g, "").replace(/\s+/g, " ").replace(/\( /g, "(").replace(/ \)/g, ")").trim()}`);
}

function distanceM(a: { latitude: number; longitude: number }, b: { latitude: number; longitude: number }): number {
  const rad = Math.PI / 180, dLat = (b.latitude - a.latitude) * rad, dLon = (b.longitude - a.longitude) * rad;
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(a.latitude * rad) * Math.cos(b.latitude * rad) * Math.sin(dLon / 2) ** 2;
  return 2 * 6371008.8 * Math.asin(Math.sqrt(h));
}

const fileSha256 = (path: string) => createHash("sha256").update(readFileSync(path)).digest("hex");
/** A record is the same record when it is the same row of the same release bytes. */
const recordKey = (sourceId: string, releaseSha256: string, ordinal: number, rawSha256: string) => `${sourceId}\t${releaseSha256}\t${ordinal}\t${rawSha256}`;

type TileEntry = { tile: string; spot: Awaited<ReturnType<typeof readPublishedTiles>>[number]["spots"][number] };
async function tileEntries(raw: DatabaseSync): Promise<Map<string, TileEntry>> {
  const entries = new Map<string, TileEntry>();
  for (const t of await readPublishedTiles(new SqliteD1(raw))) for (const spot of t.spots) entries.set(spot.id, { tile: t.tile, spot });
  return entries;
}

interface Live {
  releases: Map<string, { contentSha256: string; parserVersion: string }>;
  idByRecord: Map<string, string>;
  tiles: Map<string, TileEntry>;
  /** ADR-0025: every applied community release's archive row, in replay order. */
  archive: ArchiveRow[];
}

async function readSnapshot(path: string, addSourceIds: readonly string[], live: Readonly<Record<string, ReviewedFixture>>): Promise<Live> {
  const db = new DatabaseSync(path, { readOnly: true });
  try {
    if ((db.prepare("PRAGMA integrity_check").get() as Record<string, string>).integrity_check !== "ok") refuse("snapshot integrity_check failed");
    if (db.prepare("PRAGMA foreign_key_check").all().length) refuse("snapshot has foreign key violations");
    const expected = migratedSqlite();
    try {
      const want = schemaOf(expected), got = schemaOf(db);
      if (want.join("\n") !== got.join("\n")) {
        refuse(`snapshot schema does not match this checkout's migrations (${want.filter(s => !got.includes(s)).length} missing, ${got.filter(s => !want.includes(s)).length} unexpected objects)`);
      }
    } finally { expected.close(); }
    if (!db.prepare("SELECT 1 FROM promotion_v4_completions").get()) refuse("snapshot is not a completed v4 promotion");

    const releases = new Map<string, { contentSha256: string; parserVersion: string }>();
    const communityReleases = new Set<string>();
    for (const r of db.prepare("SELECT source_id, content_sha256, parser_version, status, is_current FROM source_releases ORDER BY source_id, release_id").all() as Record<string, string | number>[]) {
      const id = String(r.source_id);
      // ADR-0025: community releases are rebuilt from their archive rows, one release per applied application.
      if (id === COMMUNITY_SOURCE_ID) {
        if (r.status !== "applied") refuse(`${id}: a community release that is not applied cannot be rebuilt`);
        communityReleases.add(String(r.content_sha256));
        continue;
      }
      if (!Object.hasOwn(live, id)) refuse(`snapshot carries ${id}, which has no reviewed fixture to rebuild from`);
      if (r.status !== "applied" || r.is_current !== 1 || releases.has(id)) refuse(`${id}: only one current applied release per source is supported`);
      releases.set(id, { contentSha256: String(r.content_sha256), parserVersion: String(r.parser_version) });
    }
    for (const id of addSourceIds) if (releases.has(id) || db.prepare("SELECT 1 FROM sources WHERE source_id=?").get(id)) refuse(`${id} already exists in the snapshot`);
    if (db.prepare("SELECT 1 FROM spots WHERE merged_into IS NOT NULL").get()) refuse("snapshot has merged spots; cross-source merges are not rebuilt");

    const idByRecord = new Map<string, string>();
    const links = db.prepare(
      `SELECT r.source_id, r.content_sha256, sr.ordinal, sr.raw_sha256, sse.spot_id
       FROM spot_source_entities sse
       JOIN source_record_entities sre USING (source_entity_id)
       JOIN source_records sr ON sr.record_id = sre.record_id AND sr.release_id = sre.release_id
       JOIN source_releases r ON r.release_id = sr.release_id`).all() as Record<string, string | number>[];
    const linkedSpots = new Set<string>();
    for (const l of links) {
      const key = recordKey(String(l.source_id), String(l.content_sha256), Number(l.ordinal), String(l.raw_sha256));
      if (idByRecord.has(key) || linkedSpots.has(String(l.spot_id))) refuse(`snapshot links ${l.spot_id} ambiguously`);
      idByRecord.set(key, String(l.spot_id));
      linkedSpots.add(String(l.spot_id));
    }
    const tiles = await tileEntries(db);
    if (tiles.size === 0) refuse("snapshot publishes no spots");
    for (const id of tiles.keys()) if (!linkedSpots.has(id)) refuse(`published spot ${id} has no source record link`);
    const archive = db.prepare("SELECT * FROM community_publication_archive ORDER BY applied_at, application_id").all() as unknown as ArchiveRow[];
    // A scrubbed row has no release left; every other row names one, and every community release has its row.
    const archived = new Set(archive.filter(a => a.scrubbed_at === null).map(a => a.release_content_sha256));
    for (const sha of communityReleases) if (!archived.has(sha)) refuse(`community release ${sha} has no archive row; it cannot be rebuilt under its ID`);
    for (const a of archive) if (a.scrubbed_at === null && !communityReleases.has(a.release_content_sha256)) refuse(`archive row ${a.application_id} names no community release in the snapshot`);
    return { releases, idByRecord, tiles, archive };
  } finally { db.close(); }
}

export interface IdPreservingReport {
  status: "completed";
  snapshotSha256: string;
  outputSha256: string;
  preservedPublishedSpots: number;
  addedSpots: Record<string, number>;
  publishedSpots: number;
  tiles: number;
  /** ADR-0025: community spots rebuilt from the archive, and those that stay held. */
  rebuiltCommunitySpots: number;
  heldCommunitySpots: string[];
  scrubbedCommunitySpots: string[];
  community?: CommunityChanges;
}

/** What a community step (publish-accepted, a hold or a lift, run on the rebuilt database) changed, as the caller declares it. */
export interface CommunityChanges { added: string[]; held: string[]; lifted: string[] }
export type CommunityStep = (db: SqliteD1, now: string) => Promise<CommunityChanges>;

export async function buildIdPreservingInput(snapshotPath: string, outputPath: string, addSourceIds: readonly string[], options: {
  now: string; expectedAdded?: number; duplicateRadiusM?: number;
  liveSources?: Readonly<Record<string, ReviewedFixture>>; additiveSources?: Readonly<Record<string, ReviewedFixture>>;
  /** ADR-0025: run on the rebuilt database after the archive replay, before the output checks (reports:publish). */
  community?: CommunityStep;
  /**
   * ADR-0025 §PII: spots held for personal information whose archived content is removed in this rebuild. Their
   * rows keep the IDs, digests and hold; nothing of the listing (name, pin, claims, report IDs) reaches the output.
   */
  scrub?: { spotIds: readonly string[]; scrubbedBy: string };
}): Promise<IdPreservingReport> {
  const liveSources = options.liveSources ?? LIVE_SOURCES, additiveSources = options.additiveSources ?? ADDITIVE_SOURCES;
  const snapshot = resolve(snapshotPath), output = resolve(outputPath), partial = `${output}.partial`;
  if (!existsSync(snapshot)) refuse(`snapshot ${snapshotPath} does not exist`);
  if (snapshot === output) refuse("output must differ from the snapshot");
  if (existsSync(output) || existsSync(partial)) refuse(`output ${outputPath} already exists`);
  if (addSourceIds.length === 0 && !options.community && !options.scrub?.spotIds.length) refuse("no sources requested");
  if (new Set(addSourceIds).size !== addSourceIds.length) refuse("duplicate source in request");
  for (const id of addSourceIds) if (!Object.hasOwn(additiveSources, id)) refuse(`${id} is not a reviewed additive source`);

  // A source promoted by an earlier run is live from then on: the next snapshot carries it, so it is rebuilt too.
  // One ID in both lists would make the rebuild fixture ambiguous; refuse instead of letting one silently win.
  for (const id of Object.keys(liveSources)) if (Object.hasOwn(additiveSources, id)) refuse(`${id} is in both the live and the additive sources`);
  const rebuildable: Readonly<Record<string, ReviewedFixture>> = { ...liveSources, ...additiveSources };
  const snapshotSha256 = fileSha256(snapshot);
  const live = await readSnapshot(snapshot, addSourceIds, rebuildable);
  if (fileSha256(snapshot) !== snapshotSha256) refuse("snapshot changed while it was read");
  const liveIds = new Set([...live.idByRecord.values(), ...live.archive.map(a => a.spot_id)]);

  const raw = new DatabaseSync(partial);
  try {
    raw.exec("PRAGMA foreign_keys=ON;");
    for (const file of migrationFiles()) applyMigration(raw, readFileSync(new URL(`../migrations/${file}`, import.meta.url), "utf8"));
    const db = new SqliteD1(raw);
    const issued = new Set<string>();
    const ingestSource = async (id: string, { adapter, release, fixture }: ReviewedFixture, idFor: (recordId: number) => string) => {
      if (adapter.registry.sourceId !== id) refuse(`${id} maps to adapter ${adapter.registry.sourceId}`);
      if (!(await ensureReviewedSource(db, id, options.now)).created) refuse(`${id} registry row already existed`);
      const bytes = new Uint8Array(readFileSync(new URL(fixture, import.meta.url)));
      const ingest = await ingestRelease(db, adapter, bytes, release);
      await recordReviewedAnchors(db, adapter, await sha256Hex(bytes), options.now);
      const queue = (await observeRelease(db, adapter, ingest.releaseId)).map(o => idFor(o.recordId));
      let next = 0;
      const resolved = await resolveFirstRelease(db, adapter, ingest.releaseId, { now: options.now, newSpotId: () => {
        if (next >= queue.length) refuse(`${id}: resolve asked for more spot IDs than it has observations`);
        return queue[next++];
      } });
      if (resolved.status !== "resolved" || next !== queue.length) refuse(`${id} did not resolve as one first release`);
      return { releaseId: ingest.releaseId, spotIds: resolved.spotIds };
    };
    const freshId = () => {
      const id = newSpotId();
      if (liveIds.has(id) || issued.has(id)) refuse(`spot ID collision ${id}`);
      issued.add(id);
      return id;
    };

    for (const id of Object.keys(rebuildable).filter(s => live.releases.has(s))) {
      const want = live.releases.get(id)!;
      const record = (recordId: number) => {
        const r = raw.prepare("SELECT r.content_sha256, sr.ordinal, sr.raw_sha256 FROM source_records sr JOIN source_releases r USING(release_id) WHERE sr.record_id=?").get(recordId) as Record<string, string | number>;
        if (r.content_sha256 !== want.contentSha256) refuse(`${id}: the reviewed fixture (${r.content_sha256}) is not the live release (${want.contentSha256})`);
        return live.idByRecord.get(recordKey(id, String(r.content_sha256), Number(r.ordinal), String(r.raw_sha256))) ?? freshId();
      };
      const { releaseId } = await ingestSource(id, rebuildable[id], record);
      const parser = (raw.prepare("SELECT parser_version FROM source_releases WHERE release_id=?").get(releaseId) as { parser_version: string }).parser_version;
      if (parser !== want.parserVersion) refuse(`${id}: parser ${parser} differs from the live ${want.parserVersion}`);
    }
    // ADR-0025: replay every archived community application at its own time, under its own spot ID. The archive row is
    // re-hashed, the import and apply run through their usual guards, and the rebuilt release must be the archived one.
    const scrubNow = new Set(options.scrub?.spotIds ?? []);
    for (const id of scrubNow) {
      const row = live.archive.find(a => a.spot_id === id);
      if (!row || row.scrubbed_at !== null) refuse(`scrub: ${id} is not an unscrubbed community spot of the snapshot`);
      if (row!.hold_reason !== "personalInformation") refuse(`scrub: ${id} is not held for personal information; hold it first (reason personalInformation)`);
    }
    if (scrubNow.size && !/^[a-zA-Z0-9._-]{1,64}$/.test(options.scrub!.scrubbedBy)) refuse("scrub: scrubbedBy must be an operator name");
    const scrubbedRows = live.archive.filter(a => a.scrubbed_at !== null || scrubNow.has(a.spot_id));
    // Scrubbed rows are carried as rows only: no import, no spot, no release. Their spot IDs stay reserved (liveIds).
    for (const a of scrubbedRows) {
      const now = scrubNow.has(a.spot_id);
      raw.prepare(`INSERT INTO community_publication_archive (application_id, artifact_sha256, artifact_json, release_content_sha256, spot_id, applied_at,
          hold_operation_id, hold_reason, held_by, held_at, hold_history_json, scrubbed_at, scrubbed_by) VALUES (?,?,NULL,?,?,?,?,?,?,?,?,?,?)`)
        .run(a.application_id, a.artifact_sha256, a.release_content_sha256, a.spot_id, a.applied_at, a.hold_operation_id, a.hold_reason, a.held_by, a.held_at,
          a.hold_history_json, now ? options.now : a.scrubbed_at, now ? options.scrub!.scrubbedBy : a.scrubbed_by);
    }
    const replayed = live.archive.filter(a => !scrubbedRows.includes(a));
    for (const row of replayed) {
      const at = new Date(row.applied_at);
      const imported = await importCommunityArtifact(db, await archivedArtifactBytes(row), { now: at });
      if (imported.status !== "imported") refuse(`archive ${row.application_id} did not re-import (${imported.status}${imported.status === "refused" ? `: ${imported.reason}` : ""})`);
      const applied = await applyCommunityApplication(db, row.application_id, { now: at, newSpotId: () => row.spot_id });
      if (applied.status !== "applied" || applied.spotId !== row.spot_id) refuse(`archive ${row.application_id} did not re-apply as ${row.spot_id}`);
      const release = raw.prepare("SELECT content_sha256 FROM source_releases WHERE release_id=?").get(applied.releaseId) as { content_sha256: string };
      if (release.content_sha256 !== row.release_content_sha256) refuse(`archive ${row.application_id} rebuilt a different community release`);
      await archiveAppliedApplication(db, { applicationId: row.application_id, artifactBytes: await archivedArtifactBytes(row) });
    }
    const addedSpots: Record<string, number> = {};
    for (const id of addSourceIds) addedSpots[id] = (await ingestSource(id, additiveSources[id], freshId)).spotIds.length;
    await publishTiles(db, { now: options.now });
    // Holds survive the rebuild (ADR-0024). Each lifted hold is re-recorded and lifted again, so its operation ID stays
    // used; then each active hold, with its own operation, reason, operator and time.
    for (const a of replayed) {
      for (const h of JSON.parse(a.hold_history_json) as ArchivedLiftedHold[]) {
        const held = await holdCommunitySpot(db, { spotId: a.spot_id, reason: h.reason as OperatorHoldReason, heldBy: h.heldBy, operationId: h.operationId, now: new Date(h.heldAt) });
        const lifted = await liftCommunitySpotHold(db, { spotId: a.spot_id, operationId: h.operationId, basis: h.basis as OperatorLiftBasis, liftedBy: h.liftedBy, now: new Date(h.liftedAt) });
        if (held.status !== "held" || lifted.status !== "lifted") refuse(`lifted hold ${h.operationId} on ${a.spot_id} did not replay`);
      }
    }
    const heldBefore = replayed.filter(a => a.hold_operation_id !== null);
    for (const a of heldBefore) {
      const held = await holdCommunitySpot(db, { spotId: a.spot_id, reason: a.hold_reason as OperatorHoldReason, heldBy: a.held_by!, operationId: a.hold_operation_id!, now: new Date(a.held_at!) });
      if (held.status !== "held") refuse(`hold ${a.hold_operation_id} on ${a.spot_id} did not replay`);
    }
    let community: CommunityChanges | undefined;
    if (options.community) {
      community = await options.community(db, options.now);
      await publishTiles(db, { now: options.now });
    }
    const declaredHeld = new Set(community?.held ?? []), declaredLifted = new Set(community?.lifted ?? []), declaredAdded = new Set(community?.added ?? []);
    for (const id of declaredLifted) if (!heldBefore.some(a => a.spot_id === id)) refuse(`lifted spot ${id} was not held in the snapshot`);
    for (const id of declaredHeld) if (!live.tiles.has(id) || !live.archive.some(a => a.spot_id === id)) refuse(`held spot ${id} is not a published community spot of the snapshot`);

    if (raw.prepare("PRAGMA foreign_key_check").all().length) refuse("output has foreign key violations");
    const tiles = await tileEntries(raw);
    for (const [id, entry] of live.tiles) {
      const now = tiles.get(id);
      if (declaredHeld.has(id)) { if (now) refuse(`held spot ${id} is still published`); continue; }
      if (!now) refuse(`live published spot ${id} is not published in the output`);
      if (JSON.stringify(now) !== JSON.stringify(entry)) refuse(`live published spot ${id} changed its tile or public tile entry`);
    }
    for (const a of heldBefore) if (!declaredLifted.has(a.spot_id) && tiles.has(a.spot_id)) refuse(`held spot ${a.spot_id} became published without a lift`);
    for (const id of declaredLifted) if (!tiles.has(id)) refuse(`lifted spot ${id} is not published`);
    const added = [...tiles.values()].filter(e => !live.tiles.has(e.spot.id) && !declaredLifted.has(e.spot.id));
    for (const e of added) if (e.spot.sourceIds.includes(COMMUNITY_SOURCE_ID) && !declaredAdded.has(e.spot.id)) refuse(`community spot ${e.spot.id} was published without being declared`);
    if (declaredAdded.size) addedSpots[COMMUNITY_SOURCE_ID] = declaredAdded.size;
    const addedTotal = Object.values(addedSpots).reduce((a, b) => a + b, 0);
    const allowedSources = new Set([...addSourceIds, ...(declaredAdded.size ? [COMMUNITY_SOURCE_ID] : [])]);
    if (added.some(e => (!issued.has(e.spot.id) && !declaredAdded.has(e.spot.id)) || e.spot.sourceIds.some(s => !allowedSources.has(s)))) refuse("a spot outside the requested sources became published");
    if (added.length !== addedTotal) refuse(`${addedTotal} new spots were resolved but ${added.length} are published`);
    if (options.expectedAdded !== undefined && addedTotal !== options.expectedAdded) refuse(`expected ${options.expectedAdded} new spots, got ${addedTotal}`);
    const radius = options.duplicateRadiusM ?? DUPLICATE_RADIUS_M;
    // A spot a lift restores in this run is a location like any live one: nothing new may sit within the radius.
    const livePoints = [...live.tiles.values(), ...[...declaredLifted].map(id => tiles.get(id)!)].map(e => e.spot);
    for (const { spot } of added) {
      if (!SPOT_ID.test(spot.id)) refuse(`malformed spot ID ${spot.id}`);
      if (livePoints.some(p => distanceM(p, spot) < radius)) refuse(`new spot ${spot.id} is within ${radius} m of a live published spot`);
      // A new community spot is also a duplicate of anything else added in the same run (two reports of one place).
      if (declaredAdded.has(spot.id) && added.some(o => o.spot.id !== spot.id && distanceM(o.spot, spot) < radius)) {
        refuse(`new community spot ${spot.id} is within ${radius} m of another spot added in this run`);
      }
    }
    // A lifted spot returns to a map that may have changed while it was held: it must not duplicate anything listed.
    for (const id of declaredLifted) {
      const spot = tiles.get(id)!.spot;
      if ([...tiles.values()].some(e => e.spot.id !== id && distanceM(e.spot, spot) < radius)) refuse(`lifted spot ${id} is within ${radius} m of another listed spot`);
    }
    const heldNow = (raw.prepare("SELECT spot_id FROM community_publication_archive WHERE hold_operation_id IS NOT NULL ORDER BY spot_id").all() as { spot_id: string }[]).map(r => r.spot_id);
    const report = { preservedPublishedSpots: live.tiles.size - declaredHeld.size, addedSpots, publishedSpots: tiles.size, tiles: (raw.prepare("SELECT count(*) n FROM tile_snapshots").get() as { n: number }).n,
      rebuiltCommunitySpots: replayed.length, heldCommunitySpots: heldNow,
      scrubbedCommunitySpots: scrubbedRows.map(a => a.spot_id).sort(), ...(community ? { community } : {}) };
    raw.close();
    renameSync(partial, output);
    return { status: "completed", snapshotSha256, outputSha256: fileSha256(output), ...report };
  } catch (error) {
    if (raw.isOpen) raw.close();
    rmSync(partial, { force: true });
    throw error;
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const argv = process.argv.slice(2), args = new Map<string, string>();
  for (let i = 0; i < argv.length; i += 2) {
    if (!["--snapshot", "--out", "--add", "--expect-added"].includes(argv[i]) || !argv[i + 1] || argv[i + 1].startsWith("--") || args.has(argv[i])) throw new Error(`invalid/missing/duplicate option: ${argv[i]}`);
    args.set(argv[i], argv[i + 1]);
  }
  const snapshot = args.get("--snapshot"), out = args.get("--out"), add = args.get("--add");
  if (!snapshot || !out || !add) throw new Error("usage: promotion:id-preserving --snapshot <live.sqlite> --out <new.sqlite> --add a,b,c [--expect-added N]");
  if ([snapshot, out].some(p => /^(https?:|file:)/.test(p) || p === ":memory:")) throw new Error("--snapshot and --out must be local file paths");
  const expectedAdded = args.has("--expect-added") ? Number(args.get("--expect-added")) : undefined;
  if (expectedAdded !== undefined && !Number.isSafeInteger(expectedAdded)) throw new Error("--expect-added must be an integer");
  console.log(JSON.stringify(await buildIdPreservingInput(snapshot, out, add.split(","), { now: isoSeconds(new Date()), expectedAdded }), null, 2));
}
