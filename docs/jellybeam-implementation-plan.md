# Jellybeam approach in Pelagica — implementation plan

Source of the approach: `~/code/jellybeam-main`. This is an Android TV app
(Kotlin/Compose over a Rust core). Pelagica is a tvOS app in Swift/SwiftUI.
This plan ports the engineering approach, not the code.

Related analysis: `docs/jellybeam-performance-analysis.md`.

## 1. Goal

Make Home, library browsing and search local-first. A SQLite mirror of the
Jellyfin library feeds the screens. Network sync runs in the background.
The UI draws from the mirror before the server answers.

Keep SwiftUI and the current image pipeline for phases 1–4. Do not turn this
into a Rust/FFI port or a UIKit rewrite. Those are separate decisions.

Target devices: Apple TV HD (A8, 2 GB RAM) and Apple TV 4K 1st generation
(A10X, 3 GB RAM). Measure on physical devices.

## 2. What Jellybeam does

### Data and queries
- `media-cache` is a SQLite mirror. Browse reads never wait on the network.
- Tables: `meta`, `views`, `items` (columns plus the full DTO in a blob),
  and small join tables. Indexes match the exact browse, latest, resume,
  parent-order and grid-sort queries.
- Reads use a small read-only connection pool. WAL mode, 128 MB mmap,
  statement cache 32, 2 s busy timeout.
- One read-write connection owns all writes. Writes are queued, batched and
  committed in order. A change feed tells the UI what changed.
- The database is a disposable cache. `schema_version` in `meta` is checked
  on open. A mismatch drops the DB and rebuilds it. No migrations.
- Home is built by the core in one call: Continue Watching, Next Up,
  Favorites, then one Latest shelf per visible library. Shelf size is 20.
- Continue Watching uses watch grace windows: ignore under 2 min, treat a
  movie with 10 min left or other video with 2 min left as watched, capped
  at 20% of runtime. The same rule is used in the SQL predicate and index.
- Next Up is refreshed from `/Shows/NextUp`, with a 1.5 s cooldown that
  collapses bursts into one request.
- Library grids read every matching card from the mirror in one read. They
  do not use OFFSET pagination because concurrent sync can duplicate or skip
  rows. The UI virtualises the list at render time.

### Sync
- Initial sync: views, then Resume, Next Up and latest shelves, then library
  breadth in priority order. Favorites run later.
- Pages: 500 items, ID sweeps 1000, WebSocket deltas 100. Page walk is
  bounded (2000 pages).
- Warm launch: views, guarded Resume refresh, flatten/repair root parents,
  build index groups, then delta sync, reconcile, then favorites.
- Delta sync uses `minDateLastSaved` with a 5-minute overlap. Every write is
  an idempotent upsert keyed by item id.
- Reconcile compares local and server counts and newest IDs, heals misses,
  and prunes a library only after a full walk with the walk's ID set.
- Sync pauses while the app is in the background and yields during playback.
- Watch state has write guards so a stale background fetch cannot overwrite
  a fresh local play/stop report.
- Root items are flattened onto the library view ID because Jellyfin's
  `/Items?ParentId=view` flattens physical folders server-side.

### Startup, focus, images
- UI first. Cached Home snapshot is shown with a stale flag, then refreshed.
  Non-critical checks run after the first frame.
- Back-stack pages stay alive. Focus is restored by stable key: remembered
  key first, then selected/current item, then named fallback. Refresh guards
  restore focus after a content change.
- Images: server-sized art, own connection pool, memory + disk caches,
  150 ms crossfade only for network loads, retry with backoff, bucketed
  image widths so screens share cache entries. Images are never in SQLite.
  Android's `RGB_565` bitmap trick is platform-specific.

### Measurement
- Debug-gated phase marks for startup, FFI call time, image load time and
  frame metrics. Numbers come from release builds on real hardware.

## 3. Port, adapt, do not copy

| Jellybeam piece | Decision for Pelagica |
|---|---|
| SQLite mirror, single writer, read pool, disposable schema | **Port.** Core of the plan. Use Swift and system SQLite3. |
| Sync ordering, paged breadth, delta, reconcile, prune, write guards | **Port.** Adapt to Swift concurrency and JellyfinSDK APIs. |
| Local Home and library queries | **Port.** Return data in shapes the existing models already use. |
| Watch grace rules | **Adapt after parity check.** Pelagica currently uses server `/Resume` and `/Shows/NextUp`. Preserve server order first; decide whether to apply Jellybeam's grace windows once both are compared. |
| Cached snapshot before network | **Port.** Existing `ShelfCache` is the starting point and will be replaced by the mirror for Home/library. |
| Stable-ID focus restore and retained pages | **Later phase.** Port the rules, not Compose's focus implementation. SwiftUI `NavigationStack` needs a separate design spike. |
| Image buckets, retry/backoff, cache rules | **Port selected parts** into the existing ImageIO pipeline. Do not add Nuke in this plan. |
| Rust core, UniFFI, Kotlin | **Do not copy.** Write Swift services. |
| Compose focus subsystem | **Do not copy.** Use SwiftUI focus features. |
| Media3/FFmpeg, ExoPlayer, Android baseline profiles/R8, `RGB_565`, `image_lru` | **Do not copy.** Platform-specific or dropped in Jellybeam. |

## 4. Target architecture for Pelagica

### 4.1 New components

- `MirrorDatabase` (Swift actor or serial queue):
  - Owns the SQLite file for the active server/user profile.
  - One write connection, a small pool of read-only connections, WAL mode.
  - Runs schema creation, version check, drop-and-rebuild, and cleanup.
  - Never blocks the main actor. Queries run off-main and return Sendable
    value types.
- `MirrorSchema` / `MirrorItem`:
  - SQL DDL, column extraction from `BaseItemDto`, DTO JSON encode/decode.
  - Date encode/decode must round-trip with JellyfinAPI's model.
- `MirrorSync`:
  - Serial sync coordinator per profile. Owns sync state, page walks,
    deltas, reconcile and prune.
  - Listens to playback/background state and pauses low-priority work.
  - Emits change notifications (`MirrorChange`) after each commit.
- `MirrorQueries`:
  - Home snapshot for the current `HomeLayout`.
  - Library grid page, favorites page, media bar items, and later search.
- `MirrorCoordinator` (owned by `AppState`):
  - Opens the mirror on profile activation, starts sync, closes and deletes
    it on sign-out/removal, clears it with the Settings cache action.

Recommended storage choice: system `SQLite3` C API behind a small Swift
wrapper. Project currently has no SQLite package. `GRDB` is an alternative
if the wrapper becomes too large, but adds a dependency.

### 4.2 Storage and schema

- File per profile: `Caches/PelagicaMirror/<profile-uuid>.sqlite`.
  Use Application Support instead only if offline browsing is required.
- `meta(key, value)`: `schema_version`, delta cursor, last full sync.
- `views`: id, name, collection_type, item_type, sort_index.
- `items`: id primary key, parent_id, series_id, season_id, item_type,
  name, sort_name, index_number, parent_index_number, production_year,
  premiere_date, runtime_ticks, date_created, played, playback_position_ticks,
  play_count, is_favorite, unplayed_item_count, image tags (primary,
  backdrop, thumb, logo, series primary and ancestor fallbacks), library_id,
  last_played_date, overview, is_virtual, series_name, location_type,
  resume_rank/next_up_rank (for server-ordered rows), dto BLOB, updated_at.
- `dto` stores JSON for the fields fetched, not a full media-source payload.
  Store only what the card/detail-open path needs. Decode off-main.
- `views` are replaced on each views sync.
- Indexes:
  - browse: `(parent_id, item_type, sort_name COLLATE NOCASE, id)`
  - latest: `(library_id, item_type, date_created DESC, id)`
  - series: `(series_id, parent_index_number, index_number)`
  - parent order: `(parent_id, parent_index_number, index_number)`
  - resume: partial index on `last_played_date DESC, id` filtered by
    in-progress grace SQL
  - grid sort indexes for the sort options Pelagica exposes
- WAL, `synchronous=NORMAL`, `busy_timeout=2000`. Start mmap at 64 MB on
  2 GB devices and measure; 128 MB matches Jellybeam but is not a law.
- On schema mismatch, delete `.sqlite`, `-wal` and `-shm`, then rebuild.
- If the DB cannot open or is corrupt, delete and resync. Do not crash the
  app; fall back to the existing network path for that session.

### 4.3 Sync engine

Triggers: sign-in/profile activation, app foreground, WebSocket events,
pull-to-refresh if added, and after playback stop/state changes.

Startup pass:
1. Open mirror and load views.
2. Read cached Home snapshot (stale) and show it.
3. Refresh Resume and Next Up first.
4. Sync visible libraries in order. Home-visible libraries and the current
   library grid go first. Hidden libraries are skipped for Home queries.
5. Sync favorites later.
6. Run delta sync, then reconcile. Prune only after a complete library walk.

Page sizes and bounds follow Jellybeam: 500 for breadth, 1000 for ID
sweeps, 100 for delta batches, max 2000 pages. Use stable sort order
(`SortName` or another unique sort with id) for every paged request.

Jellyfin query details:
- Request only fields the mirror/card/detail-open needs. Include `Overview`,
  `OriginalTitle`, `SeriesName`, `DateCreated`, `PremiereDate`,
  `ImageBlurHashes`, `ParentId`, `SeriesPrimaryImageTag`, `Genres`,
  `SortName`, plus user data and needed image types.
- Media libraries supported in phase 1: movies, TV shows, box sets. Keep
  other library types on the existing network path until the mirror covers
  them.
- Flatten root items onto the library view id for browse queries, same rule
  as Jellybeam.
- TV libraries need series/seasons/episodes in the mirror or a clear split:
  phase 1 mirrors series rows for library browsing and Home; opening a
  series detail can fetch seasons/episodes live, then later sync them.
- Box set membership is stored separately if collection cards need it.
  Otherwise keep BoxSet detail live-fetched.
- Preserve Pelagica's `myMediaExcludes` / Home-visible library rules.
- Keep `/Resume` and `/Shows/NextUp` as sync sources. Do not derive Next Up
  from local episodes in phase 1.

Write model:
- All writes go through one writer actor. Batch a fetch page or delta group
  into one transaction. Broadcast changes after commit.
- Upserts are keyed by item id. Never trust array index as identity.
- Delta sync: `minDateLastSaved` with overlap; if the Jellyfin socket exposes
  `UserDataChanged`/`LibraryChanged`, wire those events. If not, use
  foreground delta polling and the existing debounced watch-state refresh.
- User data guard: a local play/stop/favorite report records a pending id and
  timestamp. Background writes skip pending ids or rows newer than the
  fetch start, so a stale response cannot overwrite fresh state.
- Next Up cooldown: debounce and collapse refresh requests (1.5 s as
  Jellybeam).
- Pause low-priority sync while `RemoteControlService.isPlaying == true`.
  Resume or run after playback closes, as the existing Home refresh does.
- Deletions: reconcile counts/IDs, then prune only after a full walk; never
  prune on a failed or partial walk.
- Sync is per profile. Database file is isolated, and a profile switch
  closes the old sync before opening the new one.

### 4.4 Queries and model integration

Do not rewrite the views. Adapt the view models to read from `MirrorQueries`.

**HomeModel**
- On load: bind profile, read cached mirror snapshot immediately, set
  `isLoadingConfig = false`, then start/await sync refresh.
- `HomeLayout` stays fixed in code: media bar, Continue Watching, library
  rows. Build the same `HomeRow`/`HomeSlot` shapes.
- Media bar: query mirrored movie/series items with filesystem location and
  needed fields. Until mirrored, keep the existing network fetch for this
  one section.
- Continue Watching: use server Resume/Next Up ordering stored in the mirror
  and preserve Pelagica's current merge/dedupe/sort behavior. Decide on
  Jellybeam grace windows after parity tests.
- Library rows: query one latest row per visible library, limit 10.
- Observed bug to fix while integrating: current `refreshProgressRows`
  preserves row IDs by offset. Match by row kind/library ID or item IDs so a
  refresh does not move focus to a different row.
- Keep existing network path behind a feature flag/fallback if the mirror is
  empty, not ready, or fails.

**LibraryItemsModel**
- Replace `Paths.getItems` reads with local mirror queries for libraries
  once synced.
- Support current query types and filters: library ID, collection type,
  `.favorites`, `watchFilter`, `locationTypes`, `batchSize`.
- Use keyset pagination or a consistent read snapshot, not OFFSET, so sync
  writes cannot duplicate or skip rows. Keep 48-item batches if that keeps
  SwiftUI memory low on Apple TV HD.
- `hasMore` comes from whether another local page exists. No server
  `TotalRecordCount` request.
- `HomeSeeAllView` uses the same model, so it gets local reads automatically.
- Keep the network path as fallback before the first sync completes. Avoid
  mixing local and server rows in one list; choose a source per load.

**SearchModel**
- Phase 4: local title search with an FTS5 index (item id, title, series
  name; titles only, not overview). Fall back to `/Search/Hints` if the
  mirror is not ready.
- Do not add local search in phase 1.

**ItemDetailModel**
- Keep detail network-first in phase 1. It already has `ShelfCache` for the
  last view. Later, prefill from the mirror card and fetch the full DTO for
  overview, media sources and versions, as Jellybeam does.
- Detail pages can remain mostly live; the mirror's biggest win is Home,
  library grids, See All and search.

**Image pipeline**
- Keep `ImageCache`, `HTTPCaching`, `ArtworkURL` and `ArtworkPrefetcher`.
- Centralize card pixel sizes into a small bucket set so Home, library,
  See All and prefetch share URL/cache keys. Fix `LibraryItemsModel`'s
  hard-coded 280 width mismatch with `PelagicaTheme.posterWidth`.
- Later add retry/backoff for failed art and crossfade only for network
  loads if desired. Do not add Nuke for this plan.

**Lifecycle and cache clearing**
- `AppState.activate` opens the active profile mirror and starts sync.
- `AppState.switchProfile`, `signOut`, `removeProfile` close/delete that
  profile's mirror and cancel its sync tasks.
- Settings' clear cache also clears the mirror and shows its size.
- `ShelfCache` stays until the mirror path is proven. Then remove the Home
  and library JSON caches, or keep it as a last-resort fallback.

### 4.5 Focus, screen retention and startup

- Phase 1 requirement: content refreshes must keep focus on the same item
  id. Do not reset scroll or focus when the mirror snapshot updates.
- Later phase: port Jellybeam's focus rules by stable key: remembered focus,
  then selected/current item, then named fallback. Add a refresh guard so a
  content change does not steal focus.
- Retained pages: SwiftUI `NavigationStack` rebuilds pushed pages today.
  Keeping pages alive needs a separate design (for example, view models and
  scroll/focus state stored per route in the coordinator). Do not assume a
  SwiftUI wrapper matches Jellybeam's `RetainedScreenLayer` without a spike.
- Startup: show cached mirror content first; move subtitle-style load,
  settings warm-up and other non-critical work after first frame. Keep
  `AppState` session restore non-blocking where possible.

## 5. Phased delivery

### Phase 0 — Baseline and SQLite spike
- Measure current app on Apple TV HD and 4K 1st gen: cold launch to first
  Home content, Home load time/request count/bytes, library open time,
  focus-move latency, memory after browsing 100+ cards.
- Verify system SQLite3 imports and links in the tvOS target.
- Prototype open/read/write/WAL on simulator and one device.
- Exit: baseline numbers; working SQLite prototype; no main-thread stalls.

### Phase 1 — Mirror core and background sync
- Add `MirrorDatabase`, schema, writer queue, read connections, DTO round-trip
  tests.
- Add sync for views, Resume, Next Up, visible libraries and favorites.
- Add basic Home/library queries.
- Run mirror sync in the background while the UI still uses the existing
  network path. Compare mirror output with live responses.
- Exit: full test library syncs; counts match; profile sign-out cleans DB;
  schema mismatch rebuilds; memory and sync time acceptable on Apple TV HD.

### Phase 2 — Local-first Home and library
- Switch `HomeModel` to mirrored snapshot with background refresh.
- Switch `LibraryItemsModel` and `HomeSeeAllView` to local queries, with
  network fallback while the mirror is empty.
- Preserve focus by item id across refreshes.
- Clear mirror on sign-out/cache clear; show mirror size in Settings.
- Exit: cached Home and library draw before network; server-down launch
  still shows mirrored content; no duplicates/skips; measured improvement on
  both devices; fallback path tested.

### Phase 3 — Sync hardening
- Add delta sync, WebSocket/foreground triggers, reconcile and safe prune.
- Add guarded user-data writes and pending-id logic.
- Add Next Up debounce, playback pause, foreground-only rules.
- Add multi-profile isolation, DB corruption recovery, and tests for failed
  or partial sync.
- Exit: add/edit/delete from another client shows correctly; local play/stop
  wins without stale overwrite; account switch never leaks data.

### Phase 4 — Remaining surfaces and refinements
- Local title search (FTS5, titles only) with network fallback.
- Media bar and favorites fully from mirror.
- Detail prefill from mirror card; keep full detail fetch live.
- Startup deferral; image width buckets; retry/backoff.
- Exit: Home, Search, Favorites, See All do not wait on network for cached
  data; detail opens instantly with cached card then refreshes.

### Phase 5 — Optional: focus retention and scroll restoration
- Design stable-key focus memory and page retention for SwiftUI.
- Keep pushed page models/scroll positions alive on back.
- Measure before and after; abandon if complexity or regressions outweigh
  gains.

### Later, only if measured
- More library types (music, music videos, home videos, channels).
- Box set member sync.
- UIKit `UICollectionView` grid or Nuke if SwiftUI/image profile shows a real
  bottleneck. Do not do these by default.

## 6. Testing and acceptance

Unit tests:
- schema create, version mismatch drop, corrupt DB recovery
- DTO JSON round-trip for dates, user data, tags
- watch grace SQL/query boundaries
- library query ordering/filtering and keyset paging
- sync page completion, delta overlap, idempotent upsert
- prune only after complete walk
- pending local write guard
- profile isolation and sign-out deletion

Integration:
- mock Jellyfin server or recorded fixtures with 0, 1, 200, 2000+ items
- add/remove/favorite/mark-played/change metadata while syncing
- server unreachable cold and warm launch
- profile switch and sign-out during sync
- long browse memory test on Apple TV HD and 4K 1st gen

Acceptance is relative to Phase 0 baseline, not a promised 60fps. Check
launch, Home load, library open, focus latency, memory and query duration.

## 7. Main risks

- **Sync complexity:** deltas, reconcile and prune are where stale data bugs
  live. Keep a network fallback and feature flag until tests pass.
- **DTO storage size:** storing full DTOs can bloat the DB and memory. Store
  only fetched fields and decode per page/card.
- **SQLite concurrency:** one writer, WAL, short transactions; never write
  from the main actor.
- **Page drift:** no OFFSET paging during sync; use keyset or a stable
  snapshot.
- **Behavior drift:** Pelagica's Home layout, watch filters, media bar and
  merge/sort rules differ from Jellybeam. Match Pelagica behavior first.
- **Memory on 2 GB:** avoid loading 2000 DTOs into Swift arrays at once.
- **SwiftUI focus:** local refresh can move focus if row identities change.
  Test focus on every Home/library refresh.

## 8. Decisions to confirm before coding

1. Should the mirror be a disposable cache, or must it support offline
   browsing? This decides Caches vs Application Support and sign-out rules.
2. Start with Home + library grids only, or include search/detail in the
   first release?
3. Use system SQLite3 (recommended) or add GRDB?
4. Keep current server behavior for Continue Watching/Next Up, or adopt
   Jellybeam's grace windows after comparing?
5. Keep the existing image pipeline for this work (recommended), with Nuke
   considered only if measurements show a gap?

## 9. Key references

Jellybeam:
`core/media-cache/src/{schema,sync,query,writer,pool,watch_grace}.rs`,
`core/ffi/src/home/classic.rs`, `docs/01-architecture.md`,
`docs/07-home-browse-behavior.md`, `docs/15-focus-and-selection.md`,
`docs/16-library-sort-filter.md`, `docs/10-perf-logging.md`.

Pelagica:
`Pelagica/Shared/ViewModels/{HomeModel,LibraryItemsModel,SearchModel,FavoritesModel,ItemDetailModel}.swift`,
`Pelagica/Shared/Services/{ShelfCache,ImageCache,ArtworkURL,ArtworkPrefetcher,HTTPCaching}.swift`,
`Pelagica/Shared/State/AppState.swift`,
`Pelagica/TV/UI/Home/{HomeTabView,HomeSeeAllView}.swift`,
`docs/jellybeam-performance-analysis.md`.
