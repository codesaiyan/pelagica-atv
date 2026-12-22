# Handover

Date: 2026-12-22
Repo state: clean at `8fb728f` (`perf: trim runtime work and add test clocks`)

## Current State

### Completed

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
- `swift-clocks` is integrated for test timing. See `docs/swift-clocks.md`.
  - Linked to `PelagicaTests` only.
  - `ScrubPreviewProvider`, `TrickplayTileStore`, and `HomeFocusModel` accept `any Clock<Duration>` with `ContinuousClock()` defaults.
  - Their timer tests use `TestClock`.
- English-only audio and subtitle selection remains from `1e90e82`; upscaling and forced Dolby Vision settings remain from `602d190`.

### Recent Commits

- `8fb728f` perf: trim runtime work and add test clocks
- `1e90e82` refactor(player): use English for audio and subtitle tracks
- `602d190` feat(player): add upscaling and forced Dolby Vision settings
- `cec2d88` feat(player): add server trickplay scrub previews
- `18bb589` feat(player): align player UI and next-episode prompts

## Open Work

### 1. Evaluate `swift-tagged`

Repository: https://github.com/pointfreeco/swift-tagged

Status: not evaluated. No `Tagged` types or custom ID wrapper types exist in the app today.

What it does: wraps a raw value with a tag type, so values with the same underlying type cannot be mixed by mistake. For example, a movie ID and a library ID can both be strings but become different compile-time types. It carries through `Codable`, `Equatable`, `Hashable`, `Comparable`, and literal support. It also has `TaggedTime` and `TaggedMoney` nanolibraries.

Evaluation questions:

- Which IDs are worth tagging: Jellyfin item IDs, user IDs, profile IDs, library IDs, media source IDs, stream indexes, subtitle indexes?
- How much boundary conversion is needed with `JellyfinAPI` models that expose raw `String?` IDs, GRDB rows, `UserDefaults` keys, and navigation routes?
- Does tagging remove real bug classes, or mostly add wrappers around values that already have clear names and narrow scopes?
- What is the migration cost across models, mirror rows, tests, and SwiftUI navigation?
- Does `TaggedTime` fit the many tick and second values (`ticks / 10_000_000`, `TimeInterval`, playback clock), or is it redundant with existing helpers?
- Is it worth a new dependency, build cost, and possible confusion for contributors?
- Should evaluation be a small prototype on one ID domain, not a full migration?

Decision needed: adopt, prototype one domain, or reject with reasons. Add the result here or in a dedicated design note.

### 2. Mirror database audit

Document: `docs/mirror-database-audit.md`

All database findings are still open. Suggested first steps from the audit:

1. Stop reading `dto` blobs in `pruneLibrary`, `removeItems`, and `replaceViews`; delete set-wise.
2. Fix `removeItems` search and per-row deletes, then `setCollectionMembers` writes.
3. Close the file-lifecycle gap so removal waits for view-started mirror calls.
4. Add background-safe maintenance: WAL checkpoint and `PRAGMA optimize`.
5. Fix index mismatches and the deferred-index rollout check.
6. Measure `upsert` and favorite batch updates before changing them.

### 3. Remaining clock migration

Document: `docs/swift-clocks.md`

Still on `Task.sleep` or system time:

- `HomeModel` mirror refresh debounce.
- `MirrorCoordinator` cooldown, cold slice, view refresh, sync wait, and change flush.
- Player control view timers and `ContinuousClock.Instant` hold/touch timing.
- Other view timers: message dismissal, backdrop animation, row guard release.
- `SearchModel`, `QuickConnectModel`, and `PlaybackInfoPanel` timers.
- `TrickplayTileStore` failed-sprite retry still uses `ContinuousClock.now`.

Next safe step: migrate model-owned timers and add `TestClock` tests. View timers need on-screen focus and remote checks.

### 4. Documentation status

- `docs/runtime-audit.md` still shows the audit findings and verification gaps from before implementation. Update it to mark which findings are resolved.
- `docs/swift-clocks.md` records current clock scope and remaining work.
- `docs/mirror-database-audit.md` and `docs/concurrency-audit.md` remain reference audits.

## Verification

Verified in the latest work:

- Test build passed with `swift-clocks` resolved.
- Focused tests passed: `ScrubPreviewTests`, `TrickplayTileStoreTests`, `HomeFocusLogicTests`, `HomeFocusModelTests`, `HomeModelTests`, `DetailPlaybackPolicyTests`, `CollectionSortingTests`, `PlaybackSessionTests`, `PlayerControlsTests`, `SecondarySubtitleTests`, `RuntimeAuditTests`, `ItemDetailModelTests`.
- SwiftLint passed on changed files.
- App built, installed, and launched on the booted simulator.

Not verified:

- No on-screen UI review of the runtime audit changes.
- No profiling or timing measurements.
- No real Jellyfin library measurements or `EXPLAIN QUERY PLAN` runs.
- No full test suite run after the latest commits.

## Useful Commands

Build, test, lint, and simulator commands are in `AGENTS.md`. Run `bash tools/generate-project.sh` after adding or removing Swift files. Use `-skipMacroValidation` with command-line `xcodebuild`.
