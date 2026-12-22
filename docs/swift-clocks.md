# Swift Clocks

Date: 2026-12-22
Package: `pointfreeco/swift-clocks` (`Clocks`, version `1.1.1` from)

## Scope

`Clocks` is linked to the `PelagicaTests` target only. Production code does not import the package. Timer components accept the standard `any Clock<Duration>` and default to `ContinuousClock()`.

Tests import `Clocks` and use `TestClock` to advance time without real sleeps.

## Migrated

| Component | Clock-controlled timer | Tests |
| --- | --- | --- |
| `ScrubPreviewProvider` | 60 ms debounce and `refineDelay` | `ScrubPreviewTests` |
| `TrickplayTileStore` | `prefetch(after:)` delay and failed-sprite retry | `TrickplayTileStoreTests` |
| `HomeFocusModel` | 150 ms focus debounce | `HomeFocusLogicTests` (`HomeFocusModelTests`) |
| `HomeModel` | 150 ms mirror refresh debounce | `HomeModelTests` |
| `SearchModel` | 300 ms search debounce | `SearchModelTests` |
| `QuickConnectModel` | 2 s polling | `QuickConnectModelTests` |
| `MirrorCoordinator` | 1500 ms Next Up cooldown, 10 s cold slice, 2 s view refresh, 500 ms sync wait, 100 ms change flush | `RuntimeAuditTests`, `MirrorCoordinatorTimerTests` |
| `PlaybackInfoPanel` | 1 s engine refresh polling | `PlaybackInfoPanelTests` |
| `MirrorSyncEngine` | 2 s cold start, 250 ms cold page pause, 500 ms wait-while-playing | `MirrorSyncEngineClockTests` |
| `PlayerControlsOverlay` | 3 s auto-hide, 80 ms hold tick, 0.8 s scrub commit, 1.2 s burst window | `PlayerControlTimerTests` |
| `PlaybackSession` | 1 s next-episode countdown tick, 600 ms subtitle download poll | `PlaybackSessionTests`, `SubtitleSearchTimerTests` |
| `SubtitleSearchService` | 400 ms search retry | `SubtitleSearchTimerTests` |
| `RemoteControlService` | 1 s user-data burst debounce | `RemoteControlServiceTests` |

`SeekScan` still takes explicit `ContinuousClock.Instant` instants and needs no clock injection. Hold/touch instants in `PlayerControlsOverlay` remain on `ContinuousClock`; its sleeps use the injected clock.

## Not Migrated

| Component | Timers still using `Task.sleep` or system time | Why not yet | Next step |
| --- | --- | --- | --- |
| Other view timers | Message dismissal, backdrop animation and settle delays, row guard release | UI timing with no timer tests; clock plumbing adds noise | Migrate only with UI verification and a test need |
| Player hold/touch timing | `ContinuousClock.Instant` for scan hold/release and swipe grace | `SeekScan` and the overlay store concrete instants; an injected existential clock has no named instant type | Leave unless a test needs a controlled timeline |

## Rules

- Use `any Clock<Duration>` with a `ContinuousClock()` default in production.
- Replace `Task.sleep(for:)` with `clock.sleep(for:)` in migrated code.
- Keep cancellation and generation guards after every sleep.
- Add or convert a timer test with `TestClock` when migrating a path.
- Do not use `TestClock` for pure time math that already takes instants directly.
- Do not link `Clocks` to the app target unless production code needs package types.

## Verification

- Test build passed with the package resolved.
- Focused timer tests passed: `ScrubPreviewTests`, `TrickplayTileStoreTests`, `HomeFocusLogicTests`, `HomeFocusModelTests`, `HomeModelTests`, `SearchModelTests`, `QuickConnectModelTests`, `MirrorCoordinatorTimerTests`, `MirrorSyncEngineClockTests`, `PlaybackInfoPanelTests`, `PlayerControlTimerTests`, `PlaybackSessionTests`, `SubtitleSearchTimerTests`, `RemoteControlServiceTests`.
- SwiftLint passed on the changed files.
- The app built, installed, and launched on the simulator.

No UI behavior was viewed for the player control timers or the unmigrated timer paths.
