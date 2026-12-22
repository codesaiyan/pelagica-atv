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
| `TrickplayTileStore` | `prefetch(after:)` delay | `TrickplayTileStoreTests` |
| `HomeFocusModel` | 150 ms focus debounce | `HomeFocusLogicTests` (`HomeFocusModelTests`) |

`TrickplayTileStore` failed-sprite retry still uses `ContinuousClock.now`. `SeekScan` still takes explicit clock instants and needs no clock injection.

## Not Migrated

| Component | Timers still using `Task.sleep` or system time | Why not yet | Next step |
| --- | --- | --- | --- |
| `HomeModel` | 150 ms mirror refresh debounce | Needs clock init and a refresh test through `AppState` and the mirror | Inject `any Clock<Duration>`, add a `TestClock` refresh test |
| `MirrorCoordinator` | 1500 ms Next Up cooldown, 10 s cold slice, 2 s view refresh, 500 ms sync wait, 100 ms change flush | Needs clock init and lifecycle tests with fake profile/client and database | Inject clock, test cooldown and pause/resume timing |
| Player controls | 3 s auto-hide, 80 ms hold tick, 0.8 s scrub commit, 1.2 s burst window | Sleeps live in SwiftUI `.task` modifiers and mix with `ContinuousClock.Instant` hold/touch timing | Pass a clock through the view tree or use the Clocks SwiftUI environment; verify focus and remote behavior on screen |
| Other view timers | Message dismissal, backdrop animation and settle delays, row guard release | UI timing with no timer tests; clock plumbing adds noise | Migrate only with UI verification and a test need |
| Other model timers | `SearchModel` 300 ms debounce, `QuickConnectModel` 2 s polling, `PlaybackInfoPanel` 1 s polling | Low risk but outside the first pass | Inject clock into each model and add focused tests |

## Rules

- Use `any Clock<Duration>` with a `ContinuousClock()` default in production.
- Replace `Task.sleep(for:)` with `clock.sleep(for:)` in migrated code.
- Keep cancellation and generation guards after every sleep.
- Add or convert a timer test with `TestClock` when migrating a path.
- Do not use `TestClock` for pure time math that already takes instants directly.
- Do not link `Clocks` to the app target unless production code needs package types.

## Verification

- Test build passed with the package resolved.
- Focused `ScrubPreviewTests`, `TrickplayTileStoreTests`, `HomeFocusLogicTests`, and `HomeFocusModelTests` passed.
- SwiftLint passed on the changed files.
- The app built, installed, and launched on the simulator.

No UI behavior was viewed for the unmigrated timer paths.
