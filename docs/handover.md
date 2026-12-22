# Handover

Date: 2026-12-22
Last commit: `refactor(timers): inject clock into remote control service`
Working tree: clean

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

### Recent Commits

- refactor(timers): inject clock into remote control service
- `5d33fe9` refactor(timers): inject clocks into playback timers
- `e7b436c` refactor(timers): inject clock into player controls
- `078a0f5` refactor(timers): inject clocks into panel and sync engine
- `ce4cc76` refactor(timers): inject clock into mirror coordinator
- `2e1718d` refactor(timers): inject clocks into model timers
- `4320ca8` perf(mirror): trim writes and harden database lifecycle
- `8fb728f` perf: trim runtime work and add test clocks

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

## Verification

Verified in the latest work:

- Mirror audit fixes and clock migrations passed their focused tests, including `MirrorCoordinatorTimerTests`, `MirrorSyncEngineClockTests`, `MirrorSyncEngineTests`, and `PlaybackInfoPanelTests`.
- Player control timer migration passed `PlayerControlTimerTests`, `PlayerControlsTests`, `SecondarySubtitleTests`, and `SeekScanTests`.
- Playback timer migration passed `PlaybackSessionTests`, `SubtitleSearchTests`, and `SubtitleSearchTimerTests`.
- Remote control user-data debounce passed `RemoteControlServiceTests`.
- SwiftLint passed on changed files.
- App built, installed, and launched on the booted simulator before the player timer change.

Not verified:

- No on-screen review of player control timers: auto-hide, hold tick, scrub commit, burst clear.
- No on-screen UI review of the runtime audit changes.
- No profiling or timing measurements.
- No real Jellyfin library measurements or `EXPLAIN QUERY PLAN` runs.
- No full test suite run after the latest commits.

## Useful Commands

Build, test, lint, and simulator commands are in `AGENTS.md`. Run `bash tools/generate-project.sh` after adding or removing Swift files. Use `-skipMacroValidation` with command-line `xcodebuild`.
