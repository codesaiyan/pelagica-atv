# Concurrency and Isolation Audit

Audit date: 2026-12-21
Scope: `Pelagica/` production Swift code and `project.yml`
Method: static code review

This audit checks how the app uses the main actor, worker threads, tasks, and shared state. It does not measure runtime timings. No code was changed.

## Current settings

- `project.yml` uses Swift 6.4.2.
- `SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor` makes new types main-actor isolated by default.
- `SWIFT_APPROACHABLE_CONCURRENCY: YES` is enabled. A nonisolated async function can run on the caller's actor unless it uses `@concurrent`.
- UI state and view models run on the main actor.
- The app uses no GCD queues, no manual locks, and no `@unchecked Sendable` declarations.

## Findings

### 1. Mirror sync causes repeated main-thread work (High)

**Where**

- `Pelagica/Shared/Mirror/MirrorDatabase+Writes.swift:38` emits a change after each changed library page.
- `Pelagica/Shared/Mirror/MirrorCoordinator.swift:244` receives each change on the main actor.
- `MirrorCoordinator.swift:285` bumps `revision` for each change.
- `Pelagica/TV/UI/Home/HomeTabView.swift:128` starts a new `Task` for each revision.
- `Pelagica/Shared/ViewModels/HomeModel.swift:126` calls `isReady()` and `homeSnapshot()` each time.

**Problem**

A cold sync of a large library can emit many changes. Each change starts a home refresh. These tasks overlap. They run repeated database reads and snapshot mapping. An older snapshot can also finish after a newer one and replace it.

**Fix**

Coalesce mirror changes before notifying Home. Keep one pending home refresh. Apply only the latest result. Ignore item changes that cannot change Home rows.

### 2. Stopped mirror work can outlive the database files (High)

**Where**

- `Pelagica/Shared/Mirror/MirrorCoordinator.swift:52` cancels tasks in `stop()` without waiting for them.
- `MirrorCoordinator.swift:69` removes files in `delete(profileID:)`.
- `MirrorCoordinator.swift:82` removes and reopens the database in `clearCache()`.
- `MirrorCoordinator.swift:139`, `:177`, and `:189` start library, user-data, and reconnect tasks. These tasks are not stored or cancelled.

**Problem**

An old sync can still write after profile switch, sign-out, or cache clear. It can also create a database file after the file removal. This can cause database errors or stale profile data.

**Fix**

Track every mirror task. Wait for cancellation and database close before removing files. Serialize clear, delete, and open.

### 3. Box-set play target is copied and sorted on the main actor on every read (High)

**Where**

- `Pelagica/Shared/ViewModels/ItemDetailModel+Data.swift:204` copies `boxSetItems` with `Array(...)`.
- `Pelagica/Shared/ViewModels/DetailPlaybackPolicy.swift:53` copies the items again and sorts them.
- `ItemDetailModel.playTarget` also uses this path.

**Problem**

Each read of `nextBoxSetItem` or the play target copies and sorts all loaded box-set items. Views and buttons read the play target through several computed properties. A large box set can sort on every view update.

**Fix**

Cache the playable items or next target when box-set pages load. Remove the extra array copy.

### 4. Detail hero cover renders on the main actor (Medium)

**Where**

- `Pelagica/TV/UI/ItemDetail/HeroBackdropRenderer.swift:22` draws a SwiftUI view with `ImageRenderer` on the main actor.
- `Pelagica/TV/UI/ItemDetail/ItemDetailBackdrop.swift:103` calls it for each backdrop update.

**Problem**

The render size is small and the code waits 100 ms before loading. A slow render can still delay the main thread.

**Fix**

Cache covers by colors, aspect ratio, and text direction. Render again only when these inputs change.

### 5. QR code generation runs inside a view body (Medium)

**Where**

- `Pelagica/TV/UI/QRCodeView/QRCodeView.swift:12` calls `QRCodeGenerator.generate(from:)` in `body`.
- `Pelagica/Shared/Services/QRCodeGenerator.swift:11` creates a new `CIContext` each time.

**Problem**

A body update creates a new Core Image context and a new image on the main thread.

**Fix**

Generate the image once in `.task`. Keep it in state. Reuse one context.

### 6. Library loading tasks are not cancelled and can reset state (Medium)

**Where**

- `Pelagica/Shared/ViewModels/LibraryItemsModel.swift:160` starts an untracked `Task` from `loadMoreIfNeeded`.
- `LibraryItemsModel.swift:78` can start `reload` at the same time.

**Problem**

Old work can still finish after a filter change. It can call `defer { isLoadingMore = false }` while a newer load is active. A mirror reload can return early after a filter change and leave old state behind.

**Fix**

Keep one cancellable load task or a load generation value. Cancel it on query change and view disappearance.

### 7. Shelf cache clear races with pending saves (Medium)

**Where**

- `Pelagica/Shared/Services/ShelfCache.swift:67` removes the cache directory directly.
- `ShelfCache.swift:59` writes saves through `Task.detached` and the `Writer` actor.

**Problem**

A clear can run while a save is in flight. The save can write a file after sign-out or cache clear finishes.

**Fix**

Send clear through the same `Writer` actor. Wait for clear during sign-out.

### 8. Playback progress reports can overlap (Medium)

**Where**

- `Pelagica/Shared/Player/PlaybackSession+Reporting.swift:35` starts a new `Task` for each report.

**Problem**

On a slow server, several progress reports can be in flight together. The server can receive them out of order.

**Fix**

Use one serial reporter with coalescing. Keep only the latest position for the next send.

### 9. Subtitle lookup allocates arrays on every tick (Low)

**Where**

- `Pelagica/Shared/Player/PlayerEngineController+Playback.swift:205` calls `map(\.id)` on both cue arrays.

**Problem**

The playback clock ticks about 10 times a second. The comparison allocates two arrays on the main actor each time.

**Fix**

Compare cue IDs directly. Store the active IDs when the cue list changes.

### 10. Engine publisher queue is an assumption (Low, verify)

**Where**

- `Pelagica/Shared/Player/PlayerEngineController+Playback.swift` uses Combine sinks without `receive(on:)`.

**Problem**

The code expects AetherEngine and its clock to publish on the main actor. If the engine publishes from a worker thread, the sinks update main-actor state on the wrong thread.

**Fix**

Confirm the engine's publisher guarantee. Add `receive(on: DispatchQueue.main)` only if the engine can publish from another queue.

### 11. MirrorSyncEngine relies on its callers for off-main execution (Low, design risk)

**Where**

- `Pelagica/Shared/Mirror/MirrorSyncEngine.swift:63`, `MirrorSyncEngine+Sync.swift:59`, `MirrorSyncEngine+Live.swift:58`, and `MirrorSyncEngine+UserState.swift:21` use `@concurrent`.
- Other async methods in `MirrorSyncEngine` do not use `@concurrent`.

**Problem**

The engine runs off the main actor because its current entry points use `@concurrent`. With approachable concurrency enabled, a future call from the main actor to another async method could run on the main actor.

**Fix**

Mark every off-main entry point `@concurrent`. Add a comment that explains the rule.

### 12. Person detail loads are sequential (Low)

**Where**

- `Pelagica/Shared/ViewModels/PersonDetailModel.swift` runs `loadPerson()` before `loadFilmography()` in `load()`.

**Problem**

The two requests are independent. Waiting for the first one adds latency.

**Fix**

Run both with `async let` and await both results.

### 13. Some view tasks are not tied to view lifetime (Low)

**Where**

- `Pelagica/TV/UI/Favorites/FavoritesView.swift:58` starts `Task { await model.load() }` inside `onChange`.
- `Pelagica/TV/UI/Main/MainView.swift:57` and `:66` start nested tasks for preference loading.

**Problem**

These tasks keep running after the view or parent task is cancelled.

**Fix**

Keep a task reference and cancel it. Or await the work inside the view's `.task`.

## What is working well

- `MirrorDatabase` is an actor. GRDB reads and writes run off the main actor.
- Database open, file deletion, and disk-size checks use detached tasks.
- Mirror sync uses page limits, pause delays, cold slices, and cancellation checks.
- Library row fetches run six requests at a time.
- Nuke decodes images off the main actor. Completeness checks run in its pipeline actor.
- Artwork color sampling and license loading use `@concurrent`.
- Home and library models use structured task groups for concurrent network requests.
- Server address probing cancels the losing request.
- Main-actor state is generally isolated well. No manual locks or GCD queues are present.

## Verification gaps

- No runtime profiling was done. Main-thread delays and task overlap are not measured.
- No simulator or device test was run.
- The audit did not inspect AetherEngine's publisher isolation or Jellyfin client's decoding queue.
- The line numbers match the code on 2026-12-21.

## Resolution (2026-12-21)

All 13 findings are addressed in code. The build and the affected unit tests pass. No runtime profile was run after the changes.

1. Mirror bursts coalesce into one revision (`MirrorCoordinator.receiveChange`, 100 ms). Home keeps one pending refresh and drops stale snapshots (`HomeModel.scheduleMirrorRefresh`, generation in `mirrorDidUpdate`). `HomeTabView` no longer starts a task per revision.
2. `MirrorCoordinator` tracks WebSocket event tasks. `stop()` cancels and waits through a serial lifecycle queue before `delete` or `clearCache` removes files. `openAndSync` awaits prior cleanup and checks a lifecycle generation. `start` opens after prior cleanup.
3. Box-set playable items sort once per page load (`ItemDetailModel.boxSetPlayable`). Reads use `DetailPlaybackPolicy.nextBoxSetItem(fromPlayable:)`. `CollectionSorting.sort` takes `some Collection`.
4. `HeroBackdropRenderer.cover` caches up to 16 covers by colors, background, aspect ratio and direction.
5. `QRCodeView` renders in `.task(id:)` and keeps the image in `@State`. `QRCodeGenerator` reuses one `CIContext`.
6. `LibraryItemsModel` keeps a cancellable load task and a generation. `reload` cancels previous work. The grid views call `cancelLoading()` on disappear.
7. `ShelfCache.clear()` is async and runs through the `Writer` actor. Sign-out awaits it.
8. Playback reports go through one serial reporter with progress coalescing (`PlaybackSession.pendingReports`).
9. Subtitle cue changes compare with `zip(...).allSatisfy`, with no array allocation.
10. Verified in AetherEngine `docs/api.md` (Isolation): `AetherEngine` and `player.clock` are `@MainActor`. No `receive(on:)` is needed. The comment now records this.
11. `MirrorSyncEngine` documents the `@concurrent` entry-point rule. All four MainActor entry points are `@concurrent`.
12. `PersonDetailModel.load` runs both loads with `async let`.
13. `FavoritesView` uses `.task(id: selectedTab)`. `MainView` awaits in `.task` and cancels its scene-phase task on disappear.
