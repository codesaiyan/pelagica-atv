# Handoff: Jellybeam-style SQLite mirror for Pelagica

Date: 2026-12-17
Branch: `develop`
Last commit: `d6a50ae fix(settings): load license text off the main actor`

All mirror work below is uncommitted in the working tree.

## Goal

Make Home, library browsing, Favorites and Search local-first. A disposable SQLite mirror per profile feeds the screens. A background sync updates it from Jellyfin. The existing network paths stay as fallback until the mirror is ready.

Plan: `docs/jellybeam-implementation-plan.md`
Analysis: `docs/jellybeam-performance-analysis.md`
Reference code: `~/code/jellybeam-main`

## What is implemented

### New files

- `Pelagica/Shared/Mirror/MirrorModels.swift`
  - `MirrorJSON`: encodes and decodes `BaseItemDto` with Jellyfin API date rules.
  - `MirrorView`, `MirrorItemRecord`, `MirrorHomeSnapshot`, query/page/change types.
- `Pelagica/Shared/Mirror/MirrorDatabase.swift`
  - GRDB actor. `DatabasePool` with one writer and four read-only readers.
  - File: `Caches/PelagicaMirror/<profile-uuid>.sqlite`. Owner-only permissions.
  - `schema_version` in `meta` is checked at open. Mismatch, corrupt file, or open failure deletes the db and sidecar files and rebuilds, like Jellybeam's disposable cache.
  - WAL, `synchronous=NORMAL`, 2 s busy timeout, 128 MB mmap on readers.
  - Schema v3 tables for meta, views, items, `collection_members`, `sync_seen` (resumable cold-slice ids), and contentless FTS5 search (`name`, `original_title`, `series_name`, `unicode61 remove_diacritics 2`), joined by `items.rowid`. Search uses Jellybeam's quoted prefix terms. FTS5 falls back to `LIKE` if the virtual table cannot be created. Home snapshot runs in one read transaction. `sync_seen` is created with `IF NOT EXISTS`, so existing v3 mirrors pick it up without a rebuild.
  - Secondary indexes (resume, next-up, grid, favorite, collection membership) are deferred: they build after sync lands, off the launch path.
  - Upserts skip identical DTOs, maintain FTS with the old row's DTO, and feed a writer change stream. Favorites sync reconciles stale favorite flags. Prune uses Jellybeam's `rowid` guard. Delete cascades to child items and `collection_members`.
  - User-state sweep writes are guarded by `updated_at`, pending local ids, and resume-only inserts. WebSocket user-data patches update columns without touching DTO blobs.
  - Upsert keyed by item id. Resume and Next Up ranks are replaced per sync.
  - Local user-data updates patch columns and set a 5 s pending guard. Reads overlay columns onto the DTO.
  - Queries: Home snapshot, keyset library page, Favorites, local search, reconcile count/newest date, prune after a full walk.
- `Pelagica/Shared/Mirror/MirrorCoordinator.swift`
  - `@MainActor` owner for the active profile mirror and sync.
  - Also holds `MirrorSyncEngine`, a `nonisolated` sync worker. Its `@concurrent` entry points (`runSync`, `refreshProgress`) run the sync loops off the MainActor.
  - Opens the DB on a detached task.
  - Warm sync cooldowns: if `last_delta_sync` is under 5 min old, startup sync does no network work. Views reuse local rows for 1 h, reconcile runs at most every 15 min, favorites every 10 min, and the user-state sweep every 15 min. Delta + Resume/Next Up run on a stale warm sync. WebSocket live changes and watch-state progress refresh are not delayed by these cooldowns.
  - Cold sync is time-sliced and resumable. It waits 2 s, then runs one small Home phase (views, Resume, Next Up, newest 20 root items per library, which marks `library_home_ready_<id>`), then at most 2 pages of 200 items per slice. Slices continue 10 s later while the app is not playing. TV root (Series) finishes first, then TV detail (Season/Episode). Box-set membership syncs one box set per slice. Checkpoints use `sync_cursor_<view>_<phase>`, `sync_since_rowid_<view>_<phase>` and `sync_seen`; prune only runs when a phase completes. Favorites and warm-cache timestamps set only after all libraries and memberships finish. Failed slices stop auto-continuation and retry on the next refresh; `library_synced_<id>` for TV is set after the Series root walk, and `library_detail_synced_<id>` after episodes finish.
  - TV libraries walk Series, Season and Episode rows. Box-set libraries walk BoxSet rows and then sync each set's membership pages in server order.
  - Library walks: 500 per page, max 2000 pages, stable `SortName` order, root types flattened onto the library view id, prune only after a complete walk.
  - Delta uses `minDateLastSaved` with 5-minute overlap and cursor only advances after a complete pass.
  - Live WebSocket events apply `LibraryChanged` item fetch/remove/box-set membership refresh and `UserDataChanged` field patches. A reconnect reruns warm sync.
  - Next Up refresh debounce: 1.5 s.
  - Sync waits while `RemoteControlService.isPlaying == true`.
  - Change notifications come from the database writer change stream; `revision` and `lastChange` publish UI updates.
  - Query methods return `nil` when the mirror is not ready, so callers can fall back to the network.

### Integration changes

- `AppState.swift`
  - Owns `mirror = MirrorCoordinator()`.
  - Starts mirror on profile activation.
  - `selectProfile` activates immediately from the saved profile and stored token, using a cached `UserDto`. `getCurrentUser` refreshes the user in the background; a 401 clears the token and routes to login, while network errors keep the local UI.
  - Stops on profile switch.
  - Deletes mirror on sign-out and profile removal.
  - `notifyWatchStateChanged()` requests a debounced Next Up refresh.
- `HomeModel.swift` / `HomeTabView.swift`
  - Home waits for the local database open (not network sync), reads mirror snapshot first when ready, then refreshes the media bar from the network. Cold Home rows show from `library_home_ready_<id>` before the full walk.
  - Listens to `appState.mirror.revision`.
  - Keeps ShelfCache and network fallback until the mirror is ready.
  - Progress refresh updates Continue Watching from the mirror when ready, or network otherwise.
  - Row updates merge by stable row id, not array index.
- `LibraryItemsModel.swift`
  - Uses local keyset pages for movies, TV shows and box sets when synced.
  - Supports watch filters and location filter.
  - Favorites See All uses the same local page path.
  - TV shows with `.inProgress` filter uses local episodes in progress.
  - Keeps network fallback.
- `FavoritesModel.swift`
  - Reads local favorites when favorites sync is complete; otherwise network.
- `SearchModel.swift`
  - Uses local FTS5 title/series search when mirror is ready; otherwise `/Search/Hints`.
  - `ItemDetailModel.swift`
    - Uses local mirror rows for item details, next episode, seasons, episodes and box-set pages when synced; network fallback remains.
  - `RemoteControlService.swift` / `AppState.swift`
    - Routes live library and user-data events and reconnects to the mirror.
  - `MediaBarModel.swift`, `PlaybackSession.swift`
    - Local favorite, played and playback position writes go to the mirror guard.
- `SettingsView.swift`
  - Clear cache also clears and restarts the mirror.
  - Disk text includes mirror size.
- `MainView.swift`
  - Foreground refresh triggers mirror refresh.
  - Subtitle-style load is deferred by 250 ms after first frame.

## What is verified

- `tools/generate-project.sh` works.
- tvOS Simulator build succeeds:
  ```
  xcodebuild -project Pelagica.xcodeproj -scheme Pelagica -destination 'generic/platform=tvOS Simulator' -clonedSourcePackagesDirPath .build/SourcePackages CODE_SIGNING_ALLOWED=NO TVOS_DEPLOYMENT_TARGET=26.0 ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
  ```
- Only existing warnings remain: `UIScreen.main` deprecation, Search `itemID` deprecation, AppIntents metadata note.
- SQLite schema DDL, FTS5 table and FTS join query were checked with Python `sqlite3` in memory. Upsert SQL has 39 columns and 39 placeholders.
- Build succeeds after schema v3, episode/box-set sync, live WebSocket handlers, user-state sweep, cascade deletes, deferred indexes and writer change stream.
- Build succeeds after local-first profile activation, warm sync cooldowns and time-sliced cold sync.
- Latest build was installed and launched on booted Apple TV HD simulator `9C24C76E-1017-440A-929F-C209CC203CE8` (PID 21860). It opened to the login screen.

## Not verified

- No logged-in Jellyfin server test. No real sync, Home render, library page, Favorites, Search, profile switch, sign-out deletion, playback guard, delta, reconcile, prune, cooldown skip, cold slice resume or server-load measurement test on a real library.
- No unit test target exists yet. Plan test list is not automated.
- No measurement on physical Apple TV HD or 4K 1st gen.

## Done: sync engine off the MainActor

`MirrorSyncEngine` is a `nonisolated final class` in `MirrorCoordinator.swift`. It holds `MirrorDatabase`, `JellyfinClient`, `userID`, a `@Sendable () async -> Bool` playback check, a `@Sendable () async -> Void` Next Up callback, and a `@Sendable (String) async -> Void` error callback.

- `runSync` and `refreshProgress` are `@concurrent`, so they run on the concurrent executor, not the MainActor. All sync helpers, DTO mapping and JSON encoding run inside them.
- `MirrorCoordinator` keeps lifecycle, queries, `revision` publishing, `isSyncing` and local writes. It builds the engine and sends callbacks back to the MainActor.
- tvOS Simulator build succeeds with no diagnostics for `MirrorCoordinator.swift`.

## Next step

Run a logged-in server test (see "Not verified").

## Deferred: UI index lookups (keep separate from swift-collections)

Do not mix these UI changes into the swift-collections change. Track as a separate, measured task.

- `LibraryItemsModel.loadMoreIfNeeded(current:)` runs `items.firstIndex(where:)` on the UI thread for every cell shown by `TVPosterGrid.willDisplay`. The scan grows as pages load. `ItemDetailModel.loadMoreBoxSetItemsIfNeeded(current:)` has the same pattern for box-set pages.
- `TVEpisodeShelf` runs `currentIDs.firstIndex(of:)` in `preferredFocusEnvironments`, `scrollToEpisode` and `focusEpisode`. The focus engine can ask often. The delayed focus path also stores an index before an async delay, so it must check the item ID if the list changes.
- Safer options to evaluate later: pass the grid index directly from `TVPosterGrid` instead of looking up by ID, or keep a private `[ID: Int]` index map updated on every array change. Keep `@Published items` and `CachedPage` as arrays.
- Do not replace these arrays with `OrderedDictionary`: the views, diffable snapshots, cache Codable format and duplicate-ID handling all depend on ordered arrays. Measure with Instruments before changing.

## Done: swift-collections adoption

- Added `swift-collections` 1.6.0 directly to `project.yml`, using `DequeModule` and `OrderedCollections` only. It was already in `Package.resolved` through `swift-nio`; the license entry already existed.
- `TrickplayProvider`: `tileOrder` is now `Deque<Int>` for constant-time append/removeFirst. Removed the duplicate scan; `tileData` and `inFlight` guard duplicates.
- `ShowcaseHeroView`: `ShowcaseSeriesCache.items` is now `OrderedDictionary<String, BaseItemDto>`. At 100 entries it evicts the oldest inserted entry instead of clearing all. Cache hits stay direct lookups; insertion-order eviction, not LRU.
- `Deque` fits the tile queue. `OrderedSet` and `OrderedDictionary` removals are O(count), so they are not a general speed fix. No other collection rewrite is planned.
- Build succeeded and the simulator build was installed and launched. Trickplay scrubbing and Showcase cache retention were not checked against a logged-in server.

## Other follow-ups

- Check the local write guard under a slow server: local play/stop/favorite must win over stale background sync.
- Verify FTS5 exists on the Apple TV OS runtime (simulator Python check is not proof). The `LIKE` fallback is already coded.
- GRDB `DatabasePool` now provides a real reader pool. The `MirrorDatabase` actor still serializes its own calls.
- Media bar still uses the network fetch.
- Optional plan items not done: image retry/backoff, network-load crossfade, stable-key focus retention and page retention (phase 5).
- Once the mirror is trusted, remove or demote Home/library ShelfCache JSON files.
- Untracked docs to keep out of code commits if not wanted:
  - `docs/nuke-image-pipeline-plan.md`
  - `docs/performance-architecture-plan.md`
  - `docs/handoff-jellybeam-mirror.md` (this file)

## Working tree files touched

New:
- `Pelagica/Shared/Mirror/MirrorModels.swift`
- `Pelagica/Shared/Mirror/MirrorDatabase.swift`
- `Pelagica/Shared/Mirror/MirrorCoordinator.swift`

Modified:
- `project.yml` (GRDB package)
- `Package.resolved` (GRDB 7.12.1)
- `scripts/generate_licenses.py` (look for local package checkouts first)
- `Pelagica/Shared/Resources/licenses.json` (GRDB license)
- `Pelagica/Shared/State/AppState.swift`
- `Pelagica/Shared/ViewModels/HomeModel.swift`
- `Pelagica/Shared/ViewModels/LibraryItemsModel.swift`
- `Pelagica/Shared/ViewModels/FavoritesModel.swift`
- `Pelagica/Shared/ViewModels/SearchModel.swift`
- `Pelagica/Shared/ViewModels/MediaBarModel.swift`
- `Pelagica/Shared/ViewModels/ItemDetailModel.swift`
- `Pelagica/Shared/Player/PlaybackSession.swift`
- `Pelagica/TV/UI/Home/HomeTabView.swift`
- `Pelagica/TV/UI/Main/MainView.swift`
- `Pelagica/TV/UI/Settings/SettingsView.swift`

## Useful commands

```
tools/generate-project.sh
xcrun simctl install 9C24C76E-1017-440A-929F-C209CC203CE8 /Users/pranavrao/Library/Developer/Xcode/DerivedData/Pelagica-gxpoiesiphguyecummmytdodxpgi/Build/Products/Debug-appletvsimulator/Pelagica.app
xcrun simctl launch 9C24C76E-1017-440A-929F-C209CC203CE8 app.pelagica.atv.Pelagica
```
