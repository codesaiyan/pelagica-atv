# Application Runtime Audit

Audit date: 2026-12-22
Scope: UI, player, item detail, and app lifecycle paths outside the SQLite mirror
Method: static code review

This audit covers application runtime findings that do not belong to the mirror database audit. It does not measure runtime timings. No code changed. Database findings live in `docs/mirror-database-audit.md`.

## Status

Resolved in `8fb728f` (`perf: trim runtime work and add test clocks`). All six
findings are implemented: scoped `homeRevision`, pause and resume sync on scene
phase, cached hero slide exclusions with an empty media bar guard, early
next-episode tick exit, cached player track options, and merged box set pages.
Runtime profiling is still not done.

## Prioritized Findings

### [MEDIUM]

#### 1. Home reloads on every coarse mirror revision

- **Layer & Category:** UI / Focus and reload cost.
- **Where:** `Pelagica/TV/UI/Home/HomeTabView.swift` (`.onChange(of: appState.mirror.revision)`), `Pelagica/Shared/ViewModels/HomeModel.swift`.
- **What Happens Under the Hood:** Home reacts to every `mirror.revision` change. A change to one row triggers a Home refresh even when the visible rows did not change. `HomeModel` coalesces and debounces these loads, so the cost is bounded. Stable row IDs limit Focus risk, but a reload during Focus movement can still disturb focus restoration.
- **Optimization Goal:** Reload Home only when Home data changed.
- **Production-Safe Fix:** Publish a scoped revision for Home, or compare the new snapshot with the current one before publishing. Keep stable row IDs and test focus restoration when rows leave and return.

#### 2. Sync can run while the app is inactive or in the background

- **Layer & Category:** App lifecycle / Background work.
- **Where:** `Pelagica/Shared/Mirror/MirrorCoordinator+Lifecycle.swift`, `Pelagica/TV/UI/Main/MainView.swift`.
- **What Happens Under the Hood:** `MainView` refreshes the mirror when the scene becomes active. Nothing pauses sync when the scene becomes inactive or goes to the background. Sync can run during background time with no background task guard.
- **Optimization Goal:** Predictable sync lifetime.
- **Production-Safe Fix:** Pause or cancel sync work on inactive and background, and resume on active. Use a short background task if a commit must finish. Database maintenance remains in `docs/mirror-database-audit.md`.

### [LOW]

#### 3. Box set pages re-sort the full list on every page

- **Layer & Category:** View model / Repeated sorting.
- **Where:** `Pelagica/Shared/ViewModels/ItemDetailModel+Data.swift` (`loadBoxSetPage`).
- **What Happens Under the Hood:** After each page append, `playableBoxSetItems(from: boxSetItems)` sorts and filters the full list. Total work is O(pages × n log n).
- **Optimization Goal:** Sort only the new page and keep the existing order.
- **Production-Safe Fix:** Keep the sorted list and merge only the new page, or update the next playable item incrementally.

#### 4. Next-episode work runs on every playback tick

- **Layer & Category:** Player / Timer path.
- **Where:** `Pelagica/Shared/Player/PlaybackSession+NextEpisode.swift` (`handleTimeTick`).
- **What Happens Under the Hood:** The method runs about 10 times per second. It calls prompt and warm logic even when `nextItem` is `nil`.
- **Optimization Goal:** Skip next-episode work when there is no next item or prompt state to update.
- **Production-Safe Fix:** Return early when `nextItem` is `nil` and no prompt flags are set.

#### 5. Player control options rebuild every tick while a panel is open

- **Layer & Category:** UI / Repeated view model work.
- **Where:** `Pelagica/TV/UI/Player/PlayerControlsOverlay.swift` (`body`).
- **What Happens Under the Hood:** `trackOptions(for:)` runs on each body evaluation, and the body updates on clock changes.
- **Optimization Goal:** Build the option list only when the panel or stream list changes.
- **Production-Safe Fix:** Cache the options for the open panel and stream list, or move the list build into the panel child.

#### 6. Home hero slide set rebuilds in every body and timer path

- **Layer & Category:** UI / Repeated set building.
- **Where:** `Pelagica/TV/UI/Home/HomeTabView.swift` (`slides(in:)`, `continueWatchingIDs(in:)`).
- **What Happens Under the Hood:** `slides(in:)` builds the excluded Continue Watching ID set before it checks whether `mediaBarItems` is empty. The set is rebuilt on body and timer paths.
- **Optimization Goal:** Avoid the scan when there are no hero slides, and reuse the excluded ID set.
- **Production-Safe Fix:** Return early when `mediaBarItems` is empty. Cache the excluded ID set per row result.

## Suggested Order

1. Publish a scoped Home revision and test focus restoration.
2. Pause sync on inactive and background, and resume on active.
3. Add the early Home slides guard and cache the excluded ID set.
4. Return early in the next-episode tick when `nextItem` is `nil`.
5. Cache player control options while a panel is open.
6. Merge sorted box set pages instead of re-sorting all items.

## Verification Gaps

- No runtime profiling was done.
- No simulator or device test was run.
- No code changed.
