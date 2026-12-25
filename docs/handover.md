# Handover

Date: 2026-12-24
Last commit: `ee06457 docs: refresh handover commit state`
Working tree: AIOMetadata endpoint migration and network-load reductions are uncommitted

## Current State

### Completed

- Home row page redesign is committed in `fbdc2fa`:
  - Showcase stays as is, with auto-advance and its action pills.
  - Each home row is one page in the lower control zone over the fixed backdrop.
  - Cards align to the bottom of the page, in the showcase action area, with room for the focus ring.
  - The backdrop and hero details follow the focused card in the visible row.
  - Hero details sit 32 pt above the active row title, so the metadata line keeps the showcase four-line gap above the title.
  - When the tagline is empty, the details block shifts down one body line (32 pt).
  - Hero logo images trim transparent edges after load, so logos with different source padding align to the copy column.
  - Row snapping moves one full row page per swipe.
  - The invisible focus guard uses the row artwork height, so moving between cards does not shift the row.
- AIOMetadata endpoint migration is uncommitted:
  - `Pelagica/Shared/Services/Paths+AIOMetadata.swift` holds the AIOMetadata request builders.
  - Routes with a `userId` path variant use it: items, views, resume, user data, favorite and played writes, profile images, and known-user lookups.
  - Playback reports use `PlayingItems` routes even without a `userId` variant.
  - Existing spec routes remain only where AIOMetadata exposes no replacement.
  - `AIOMetadataPathsTests` covers the new builders; `ItemActionsTests` and `ArtworkPolicyTests` check the updated paths.
- Network-load reductions are uncommitted:
  - User-state refresh reads local leaf state first and runs a one-item played probe (`GET /Users/{userId}/Items` with `IsPlayed=true`, `IncludeItemTypes=Movie,Episode`, `Limit=1`, `EnableImages=false`). Matching total count and newest played date skip paging the full watched history.
  - Drift checks fetch only `userData` for known IDs: no fields, `EnableImages=false`, `EnableUserData=true`.
  - The resume sweep limit is `progressLimit` (20), not 100. It keeps using the total count to detect more rows.
  - Home loads library rows from the server on each launch: 11 rows per library in server order, matching the Home row limit of 10 plus one "more" row. See All and library grids load server pages of 48 from `StartIndex=0`. Library grids no longer read the mirror or seed Home items. Favorites still use the synced mirror.
  - Mirror sync pages request 48 items, matching the grid batch size and staying under AIOMetadata's default `JELLYFIN_LIST_PAGE_MAX` catalog cap, so short-page end checks stay correct.
  - `mirrorImageTypes` drops the unused `.thumb` type.
  - Trickplay loads only when scrub preview is on, server trickplay is preferred, and the item has no trickplay manifest.
- Runtime performance work is committed:
  - Segment setup scans once and returns early on empty segments.
  - Playback info panel caches static rows and only updates engine rows when values change.
  - Home methods reuse local rows and slides instead of recomputing them.
  - Subtitle overlay, track panel, mirror live updates, continue-watching merge, and Home row lookup paths have lightweight early exits or faster lookups.
- Runtime audit fixes from `docs/runtime-audit.md` are committed:
  - Home observes a scoped `homeRevision`.
  - Mirror sync pauses on inactive and background and resumes on active.
  - Home hero slide exclusions are cached and skip empty media bars.
  - Next-episode time ticks stop early when there is no successor.
  - Player track options are cached while a panel is open.
  - Box set pages merge into the sorted playable list instead of re-sorting everything.
- Mirror database audit fixes from `docs/mirror-database-audit.md` are committed (`4320ca8`):
  - Findings 1, 3, 4, 5, 8 and 9 are fixed.
  - Findings 2, 6, 7, 10-14 remain open. They need real library measurements first.
- `swift-clocks` is integrated for test timing. See `docs/swift-clocks.md`.
  - Linked to `PelagicaTests` only.
  - Migrated timers: `ScrubPreviewProvider`, `TrickplayTileStore`, `HomeFocusModel`, `HomeModel`, `SearchModel`, `QuickConnectModel`, `MirrorCoordinator`, `PlaybackInfoPanel`, `MirrorSyncEngine`, `PlayerControlsOverlay`, `PlaybackSession`, `SubtitleSearchService`, and `RemoteControlService`.
  - Player control sleeps use the injected clock through testable helpers in `PlayerControlsOverlay+Timers.swift`.
  - `PlaybackSession` uses the injected clock for the next-episode countdown tick and subtitle download polling; `SubtitleSearchService` uses it for the search retry delay.
  - Hold/touch instants in `SeekScan` and `PlayerControlsOverlay` remain on `ContinuousClock`.
- `swift-tagged` evaluation is rejected. See `docs/swift-tagged.md`.
- English-only audio and subtitle selection remains from `1e90e82`; upscaling and forced Dolby Vision settings remain from `602d190`.
- Hero artwork and focus path change is committed in `1c53e50`. It replaces the old preload and body cache peeks with one pair loader, pure hero views, and single owners. See `## Hero Artwork and Focus Path Design` below.
- Live sync reduction is committed in `05b8a30`. Libraries and rows sync once per launch. Progress, favorites, and watch state update from the mirror and WebSocket events during the session. See `## Live Sync Reduction` below.
- Build warning cleanup is uncommitted. Search hint mapping uses `id`, unused deferred index results are discarded, and the detail scroll space is nonisolated. A clean build has no Swift code warnings.

### Recent Commits

- `05b8a30` perf(sync): cut live library polling
- `1c53e50` perf: cut repeat hero artwork and sync requests
- refactor(timers): inject clock into remote control service
- `5d33fe9` refactor(timers): inject clocks into playback timers
- `e7b436c` refactor(timers): inject clock into player controls
- `078a0f5` refactor(timers): inject clocks into panel and sync engine
- `ce4cc76` refactor(timers): inject clock into mirror coordinator
- `2e1718d` refactor(timers): inject clocks into model timers
- `4320ca8` perf(mirror): trim writes and harden database lifecycle
- `8fb728f` perf: trim runtime work and add test clocks

## Hero Artwork and Focus Path Design

Status: implemented and committed in `1c53e50`, with an uncommitted follow-up to the Home focus warm. Task 1 (series resolution) is also implemented. The focus-path follow-up plan is documented below. No focus-time profiling or on-screen review has been done.

### Implemented design

Goal: cut duplicate focus-time artwork work and make the hero backdrop and logo appear in the same frame.

User decisions on risk and cost:

- Keep one small warm for the focused item only. Do not restore neighborhood prefetch.
- Sync means waiting for both images before the swap.
- Detail and Home use the same artwork sizes: 1920x1080 backdrop and 800-wide logo.
- Episodes and seasons always show series art, not their own art. The URL stays the same across episodes and seasons of one series.
- The summary sheet uses the same pair loader.

What changed:

- `Pelagica/TV/UI/Components/HeroArtwork.swift` is the single URL builder and pair loader.
  - `HeroArtwork.Size` takes backdrop width, backdrop height, and logo width per screen. `.home` and `.detail` both use 1920x1080 backdrop and 800-wide logo.
  - `HeroArtwork.urls(for:seriesItem:client:size:)` builds backdrop and logo URLs.
  - For episodes and seasons, backdrop and logo always resolve to the series. Own episode or season art is ignored.
  - `HeroArtwork.load` loads both images and returns `{key, backdrop, logo}` only after both finish.
  - `HeroArtwork.warm` resolves the series and starts loading the same hero pair for one focused item. Its task cancels when focus moves.
  - `HeroArtwork.resolveSeriesItem` checks `HeroSeriesCache`, then the mirror database, then sends `GET /Users/{userId}/Items/{seriesID}` as fallback. The API answer is saved to the cache and the mirror.
- `HomeBackdropView` and `TitleLogoView` are pure views that take `CGImage?`. Removed all body cache reads, `.task` loaders, `loaded`, `failedKey`, and the static logo dictionary.
- `HomeHeroLayout` owns the Home hero state: item, series item, artwork key, backdrop, logo. It swaps them in one animation and keeps the old hero visible while the new pair loads.
- `ItemDetailBody` owns the detail hero state. When the artwork key stays the same across episode or season focus, it keeps the current images and updates only text and facts.
- `DetailSummaryView` uses the same pair loader and shows backdrop and logo together.
- Removed Home focus prefetch: prefetcher, request map, first-row warm, neighborhood warm, and showcase prefetch. An uncommitted follow-up restores one focused-card warm in `HomeRowsView`. It starts on focus, uses the same resolved series pair as the hero, and cancels when focus moves.
- Removed showcase prefetch of all slides in `HomeTabView`. A single next-slide warm runs in showcase after the current pair is on screen. It cancels on slide change or when leaving showcase.
- Deleted `HomeHeroArtworkViews.swift`, `HomeHeroSeriesCache.swift`, `ItemDetailBackdrop.swift`, and `HeroBackdrop.swift`. Removed old hero URL functions from `DetailArtwork`; `DetailArtwork.cardBackdropURL` remains for landscape cards.
- Renamed `HomeHeroSeriesCache` to `HeroSeriesCache` in `Pelagica/TV/UI/Components/HeroSeriesCache.swift`.
- `PelagicaTests/HeroArtworkTests.swift` covers backdrop fallback, sizes, series art for episodes and seasons, stable URLs across episodes, and series-primary fallback.
- Task 1 series resolution:
  - `HeroSeriesCache` is a bounded FIFO session cache with 100 entries. The key includes server, user, and series ID.
  - Home and detail pass `appState.mirror` into `HeroArtwork.resolveSeriesItem`.
  - Lookup order: session cache, mirror database, API fallback. Mirror and API results enter the cache. API results are also written to the mirror with `mirror.enrichItem`.
  - Continue Watching and Home row requests carry hero data. `mirrorFields` includes `.taglines`. Resume, Next Up, and the user-state sweep ask for `.backdrop` and `.logo`. The live Home fallback asks for `.taglines`, `.genres`, and primary, backdrop, and logo images.
  - Movies skip series resolution. The movie DTO supplies its own backdrop, logo, facts, ratings, and taglines.

First-load behavior after the change:

- Home shows no hero details until the pair is ready.
- Detail and the summary sheet show the title text without a logo until the pair is ready.
- Old item and images stay visible while a new pair loads.

### Full focus-path plan and current state

This is the full plan from the focus-path review, updated after the change above.

#### 1. Remove the only API call on focus

Current state: Done (committed in `1c53e50`). The old `HomeHeroDetailsView.loadSeriesIfNeeded` is gone. `HomeHeroLayout.updateDisplayedItem` and `ItemDetailBody.resolveSeriesItem` call `HeroArtwork.resolveSeriesItem` after the focus settle. The lookup order is:

1. `HeroSeriesCache`: a bounded FIFO session cache, limit 100, keyed by server, user, and series ID.
2. Mirror database: `mirror.item(id:)` reads the stored series DTO.
3. API fallback: `GET /Users/{userId}/Items/{seriesID}`. The answer is stored in the cache and written to the mirror with `mirror.enrichItem`.

The chosen design is a session cache with lazy mirror lookup. The snapshot series-map option was dropped because the cache already gives one lookup path for Home and detail without new snapshot plumbing.

Movies and episodes:

- Continue Watching movies skip series resolution. The movie item supplies backdrop, logo, facts, ratings, and taglines.
- Continue Watching episodes and seasons resolve the series through the cache, mirror, then API. The series item supplies series art, facts, ratings, and taglines.
- A series row uses its own DTO. It needs no series lookup.

Supporting data changes:

- `MirrorSyncEngine.mirrorFields` now includes `.taglines`.
- Resume, Next Up, and the user-state resume sweep ask for `.backdrop` and `.logo`, so a movie or episode row can carry logo tags. The logo tag was missing before.
- Live Home fallback rows ask for `.taglines`, `.genres`, and primary, backdrop, and logo images. Continue Watching fallback asks for `.taglines`, `.genres`, `.backdrop`, and `.logo`.
- Existing mirror rows keep old data until the next sync rewrites them. Continue Watching progress sync and library delta or resync fill the new fields.

Caveats:

- A cached series can be stale if its server images, taglines, or ratings change during the session. The cache clears on restart.
- The first focus on a series in a session reads the mirror off the main thread. No focus API call occurs when the series is in the mirror.
- A cold mirror with no series row still uses the API fallback once. After that, the series is in both the mirror and the cache.

Options considered:

- Episode data only (rejected): breaks strict series art when parent image tags are missing, and drops series ratings and taglines.
- Snapshot series map (rejected): preloads `[seriesID: BaseItemDto]` in `MirrorHomeSnapshot`. Works, but adds snapshot, model, and view plumbing. Detail still needs a mirror read.
- Session cache plus mirror lookup and API write-back (chosen).

#### 2. Remove or shrink the Home focus prefetch

Current state: Done (uncommitted, B plus C chosen after trying A). Option A removed the warm, but side-swipe transitions felt slow. `HomeRowsView` now runs one warm task keyed to the focused card. `HeroArtwork.warm` resolves the series and loads the same pair as the hero. SwiftUI cancels the task when focus moves. Neighborhood, first-row, and all-slide showcase prefetch stay removed. Showcase warms only the next slide after the current pair appears, and cancels on slide change or leaving showcase.

Options:

- A. Remove the warm and rely on the hero owner load after the 150 ms settle.
- B. Keep one warm, tied to the settle task or cancelled on the next focus move.
- C. Build the warm URLs from the cached or mirror series item, so they match the final pair.

Choice: B plus C. A was tried and reverted because side-swipe transitions felt slow. User decided not to measure.

#### 3. Remove image cache lookups from view bodies

Current state: Done. Views are pure, the pair loader returns both images, and the owners hold the state. No body cache peek, static logo cache, or discarded preload remains.

Remaining note: on first load, Home shows nothing in the hero until the pair is ready, and Detail and the summary show title text without a logo until the pair is ready. Check this if it looks like a flash.

#### 4. Item detail: stop changing hero images on focus

Current state: Mostly done through the series art rule and the URL key check. Episodes and seasons always resolve to series backdrop and logo. Focus moves between episodes of the same series keep the same pair key and do not reload images. They update only text and facts. The old edge case, where an episode or season had its own logo or backdrop, is now intentionally ignored.

Still open:

- `ItemDetailBody` still owns the hero state, so each hero media change re-evaluates the whole body, including episodes, cast, and related sections. Option B from the review still applies: move the hero state and content into a child view.
- `heroTargetKey` still builds URLs in the body on each render.

#### 5. Reduce focus-driven redraws

Current state: Unchanged.

- `HomeRowsView` passes one shared `$focusedCard` to every card. Cards read the shared value. A focus move can re-evaluate all visible cards. Cards rebuild image URLs and requests in body and pass new requests to `LazyImage`.
- `HomeTabView` reads `focusModel.focusedItem` in `browsingItem(in:)`. Each 150 ms settle re-evaluates the whole Home body.
- `HomeHeroLayout.targetKey` builds URLs in body.

Options:

- Move focus ring and scale into a small overlay, outside the artwork subtree.
- Use local card `@FocusState` plus a `focusRequest` counter, like episode and cast cards.
- Move the `focusModel.focusedItem` read into a small child or into the hero layout.
- Key the hero task on item ID and image tags instead of full URLs.

Risk: changing the shared focus binding can break focus handoff and restoration on tvOS. Test row moves and hero mode changes. Measure first.

#### 6. Indirect focus work in grids

Current state: Unchanged. Correction to the old note: Favorites See All also uses `loadMoreIfNeeded`, so it counts too.

- `PosterGrid` calls `onDisplay` from each cell's `.onAppear`.
- `LibraryItemsModel.loadMoreIfNeeded` triggers at index `count - 8`. It reads the mirror, then the API when mirror data is missing. Used by Library, Home See All, and Favorites See All.
- `ItemDetailModel.loadMoreBoxSetItemsIfNeeded` triggers at `count - 8`. It reads the mirror, then the API.
- `warmFirstScreen` runs when the first page loads. It pauses while the player is active. It does not warm later pages.
- Search and Person filmography pass a no-op `onDisplay`.

Options: trigger pagination after scroll settles or after a short debounce from the focused item; raise the threshold or load at idle time; keep artwork warming at page load only. Trade-off: slower loading can make the next page feel empty when moving fast.

### Suggested order for remaining work

User decided not to measure. Choose the next steps by code review.

1. Heading 4 option B: move detail hero state into a child view.
2. Heading 5: reduce focus-driven redraws. Test focus handoff and restoration.
3. Heading 6: trigger grid pagination after scroll settles or debounce it.

### What not to remove

- The 150 ms debounces in `HomeFocusModel` and `ItemDetailView.settle`.
- `applyTracksIfAvailable`; it is memory-only.
- The pair loader and the single owner state.
- The series art rule for episodes and seasons.
- The session cache, mirror-first series lookup, and API write-back to the mirror.

### Home hero data: ratings and cache/DB findings

This checks what the Home hero displays and where that data lives. It is based on code paths, not on a real mirror file or server test.

Hero data uses `detailsItem`: the resolved series for an episode, otherwise the item itself.

What the hero shows:

- Title and logo.
- Backdrop.
- Secondary label: episode name for episodes and seasons.
- Facts: episode label plus production year, first two genres, and official rating; duration only for movie, episode, or clip when facts come from that item.
- Community rating and critic rating from `detailsItem`.
- Taglines from `detailsItem` in `HomeHeroSummary`.

Ratings:

- Ratings are `communityRating` and `criticRating` on `BaseItemDto`. They are base item fields, not `ItemFields`.
- The mirror stores the whole returned DTO in `items.dto`. A synced series DTO should already carry both ratings if the server has them. This is not confirmed on a real mirror row; confirm it once on a synced series.
- The current `Paths.userItem` call returns the full item, so ratings and taglines work there today.
- The session cache and mirror lookup keep ratings without a focus API call, as long as the series is in the mirror and the DTO has the ratings. A missing series gets one API fallback; that answer is written to the mirror.

Series from a row:

| Data | Mirror row | ShelfCache or live API fallback |
|---|---|---|
| Title, id, type | Yes | Yes |
| Backdrop and logo tags | Yes: mirror sync asks for primary, backdrop, logo | Yes now: `fetchLibraryRows` asks for primary, backdrop, logo |
| Year, official rating | Yes | Yes |
| Genres | Yes: mirror asks for `.genres` | Yes now: fallback asks for `.genres` |
| Community and critic ratings | Yes, as base fields (confirm) | Yes, as base fields (confirm) |
| Taglines | Yes now: `mirrorFields` has `.taglines` (existing rows need next sync) | Yes now: fallback asks for `.taglines` |

Media bar, Home fallback rows, and Continue Watching now request `.taglines` and `.genres`. A series row's DTO is already the series item. Existing ShelfCache rows saved before this change can still lack the new tags until they are replaced.

Continue Watching episode:

- The episode row DTO has the episode name, episode label, series id, series name, overview, progress, and runtime. It does not reliably have series logo, backdrop, year, genres, official rating, ratings, or taglines.
- The series DTO is in mirror `items` when that TV library has synced. Root series are stored by the home quick sync and the cold library walk. A cold mirror that only ran the quick home sync may only hold the newest series. An older Continue Watching series can be missing and needs a fallback.
- Resume, Next Up, the user-state sweep, and live Continue Watching fallback now ask for `.backdrop` and `.logo`. The series DTO is still the better source for series logo, backdrop, facts, ratings, and taglines.
- The mirror series DTO has logo and backdrop tags, genres, year, official rating, and probably ratings. `mirrorFields` now includes `.taglines`; existing series rows get taglines on the next rewrite.
- `HeroSeriesCache` now holds up to 100 series from the mirror or API during the session. It is empty on cold start.

Continue Watching movie:

- No series lookup. The movie row DTO supplies backdrop, logo, facts, ratings, and taglines.
- Resume, Next Up, and live fallback now request `.logo` and taglines, so the movie DTO can supply hero data. Existing rows need the next sync.

Implemented task 1 notes:

- No series map is added to `MirrorHomeSnapshot`.
- Lookup order is cache, mirror, API. API results are stored in the cache and mirror.
- The session cache has a 100-entry limit and does not mix profiles because the key includes server and user.
- Existing mirror rows need the next sync to pick up `.taglines` and logo tags.
- Ratings still need one check on a real synced series; code paths store full DTOs, but real data was not tested.

### Verification for the hero change

Verified:

- Build succeeded for tvOS Simulator.
- Focused `HeroArtworkTests` passed: 11 tests. New tests cover the cache limit, mirror-first lookup with no API call, and API fallback writing both cache and mirror.
- SwiftLint on all changed files: 0 violations.
- App installed and launched on the booted tvOS simulator.

Not verified:

- No on-screen review of the hero swap, sync of backdrop and logo, or first-load flash.
- No focus handoff or focus restoration test.
- No focus-time measurements or request counts.
- No check against a real mirror file or real server ratings.
- No check that the new sync fields populate real mirror rows after resync.
- No full test suite run.

## Live Sync Reduction

Status: committed in `05b8a30`.

- Libraries and library rows sync once per app launch. Launch clears progress, favorites, user-state, views, and reconcile markers. It keeps `last_delta_sync`.
- Reconnect clears only progress, favorites, and user-state markers. It keeps library markers.
- While the socket is connected, warm sync does not run library views, delta, or reconcile unless `last_views_sync` is missing. There is no periodic library polling.
- A real watch change schedules one debounced progress refresh after 1.5 s. A favorite-only change schedules no progress refresh.
- Local playback reports write the mirror and call `notifyWatchStateChanged()`. Local favorite actions update the mirror and bump the mirror revision.
- `UserDataChanged` patches the mirror. Watch changes emit `.continueWatching`. Favorite changes emit `.favorites`.
- `LibraryChanged` fetches added and updated IDs, removes deleted IDs, updates box-set membership, refreshes views on folder changes, and schedules Next Up refresh only when a row changed.
- `FavoritesView` reloads rows when `mirror.revision` changes while the Favorites tab is visible.
- Unchanged patches do not write to the mirror and do not trigger refreshes.

Key files:

- `Pelagica/Shared/Mirror/MirrorCoordinator+Lifecycle.swift`: launch and reconnect marker resets.
- `Pelagica/Shared/Mirror/MirrorCoordinator.swift`: request debouncing and event handlers.
- `Pelagica/Shared/Mirror/MirrorSyncEngine+Sync.swift`: launch and warm sync rules.
- `Pelagica/Shared/Mirror/MirrorSyncEngine+Live.swift`: live event handling and `LibraryChanged`.
- `Pelagica/Shared/Mirror/MirrorUserDataBatch.swift`: guarded user-data patches.
- `Pelagica/TV/UI/Favorites/FavoritesView.swift`: reload on mirror revision.

Verified:

- Focused suites passed earlier: 59 tests, 0 failures.
- `MirrorSyncEngineClockTests` passed after the `LibraryChanged` changes: 7 tests, 0 failures.
- `FavoritesModelTests` passed: 1 test, 0 failures.
- SwiftLint reports only the existing `Pelagica/Shared/Services/Strings.swift:10` `type_body_length` warning.
- App built, installed, and launched on the booted tvOS simulator.

Not verified:

- Live server `LibraryChanged` and `UserDataChanged` events.
- On-screen Favorites reload.
- Real watch-state updates from another device.
- No measurements or profiling done.

## Open Work

### 1. Remaining clock migration

Document: `docs/swift-clocks.md`

Still on `Task.sleep` or system time:

- Other view timers: message dismissal, backdrop animation and settle delays, row guard release.
- Player hold/touch instants remain on `ContinuousClock`.

Next safe step: migrate other view timers only with UI verification and a test need.

### 2. Mirror audit measurements

Document: `docs/mirror-database-audit.md`

Findings 2, 6, 7, 10-14 need real library measurements or `EXPLAIN QUERY PLAN` runs before changing code. Use a representative profile mirror, not a synthetic test database.

### 3. Documentation status

- `docs/runtime-audit.md` marks all six findings resolved; runtime profiling is still not done.
- `docs/swift-clocks.md` records current clock scope and remaining work.
- `docs/mirror-database-audit.md` and `docs/concurrency-audit.md` remain reference audits.
- `docs/handover.md` records the committed hero artwork design, the live sync reduction, the full focus-path plan, and the ratings and cache/DB findings.

## Verification

Verified in the latest work:

- Network-load reductions: tvOS Simulator build succeeded; SwiftLint on changed files passed; focused `MirrorSyncEngineTests`, `MirrorWatchStateTests`, `TrickplayScrubSourceTests`, `TrickplayTileSetTests`, and `PlaybackPreferencesTests` passed (18 tests, 0 failures). No live server request test was done.
- 48-row sync paging: build succeeded; SwiftLint passed; focused `MirrorSyncEngineTests` and `MirrorSyncEngineClockTests` passed (11 tests, 0 failures).
- Server-backed Home rows and See All: build succeeded; SwiftLint passed; focused `LibraryItemsModelTests`, `MirrorDatabaseTests`, `HomeModelTests`, `HomeRowsTransformTests`, and `MirrorSyncEngineTests` passed (38 tests, 0 failures).
- Home focus warm follow-up: build, focused `HeroArtworkTests` (11 tests), SwiftLint, and simulator install and launch passed. On-screen check not done.
- Build warning cleanup: clean build has no Swift code warnings, only the AppIntents metadata notice. `SearchResultMappingTests` (7 tests), SwiftLint, and simulator install and launch passed.
- Showcase next-slide warm: build, focused `HeroArtworkTests` and `HomeFocusLogicTests`, SwiftLint, and simulator install and launch passed. On-screen check not done.
- Mirror audit fixes and clock migrations passed their focused tests, including `MirrorCoordinatorTimerTests`, `MirrorSyncEngineClockTests`, `MirrorSyncEngineTests`, and `PlaybackInfoPanelTests`.
- Player control timer migration passed `PlayerControlTimerTests`, `PlayerControlsTests`, `SecondarySubtitleTests`, and `SeekScanTests`.
- Playback timer migration passed `PlaybackSessionTests`, `SubtitleSearchTests`, and `SubtitleSearchTimerTests`.
- Remote control user-data debounce passed `RemoteControlServiceTests`.
- SwiftLint passed on changed files.
- Hero artwork task 1: build, 11 focused tests, SwiftLint, and simulator launch passed.
- App built, installed, and launched on the booted simulator before the player timer change.

Not verified:

- No on-screen review of player control timers: auto-hide, hold tick, scrub commit, burst clear.
- No on-screen UI review of the runtime audit changes.
- No profiling or timing measurements.
- No on-screen review of the hero cache/mirror lookup.
- No real Jellyfin library measurements or `EXPLAIN QUERY PLAN` runs.
- No full test suite run after the latest commits.

## Useful Commands

Build, test, lint, and simulator commands are in `AGENTS.md`. Run `bash tools/generate-project.sh` after adding or removing Swift files. Use `-skipMacroValidation` with command-line `xcodebuild`.
