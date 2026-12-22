# Pelagica agent guide

tvOS Jellyfin app. Swift + SwiftUI. Senior tvOS engineer. Follow Apple HIG + App Review.

## Core

- Functional first. Pure funcs, value types. Side effects at edges.
- Reuse/copy code from another app: never name that app in code, comments, docs, commits, any text. Name behavior, not source.
- tvOS 26.0+. Swift 6.4.2+. Modern concurrency. Prefer async/await to closures.
- SwiftUI + `@Observable` for shared data.
- No new third-party package without asking. Approved: `JellyfinSDK` (`JellyfinAPI`), `AetherEngine`, `Nuke` (`Nuke`, `NukeUI`), `GRDB`, `Collections` (`DequeModule`, `OrderedCollections`), `IdentifiedCollections`, `LazyState` (`swiftui-lazy-state`), `Clocks` (`swift-clocks`, test target only).
- No UIKit unless requested. UIKit on purpose, no SwiftUI replacement:
  - `Pelagica/Shared/Player/NowPlayingPublisher.swift`
  - `Pelagica/TV/UI/Main/TabBarBackPressHandler.swift`
  - `Pelagica/TV/UI/Player/DirectionalHoldDetector.swift`
  - `Pelagica/TV/UI/Player/TouchpadPanView.swift`
  - `Pelagica/TV/UI/Player/TouchpadScrubDetector.swift`
- Swift Testing (`import Testing`), not XCTest.

## Concurrency

- MainActor default isolation (`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`), approachable concurrency. Strict rules.
- UI state/view models on main actor. `@Observable` UI owners `@MainActor`. Own with `@State`, or `@LazyState` when a model needs view parameters. Pass with `@Bindable`/`@Environment`.
- Off main actor: `nonisolated` types/methods, `@concurrent`, actor. `MirrorDatabase` actor, `MirrorSyncEngine` `nonisolated`. Keep SQLite/network off main actor.
- Member import visibility on. Explicit module imports, incl. Foundation/CoreGraphics in tests.

## Swift

- Avoid `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, `@EnvironmentObject` unless unavoidable or legacy/integration.
- Prefer Swift-native APIs: `replacing(_:with:)` not `replacingOccurrences`; `URL.documentsDirectory`, `appending(path:)`.
- No C-style number format (`String(format:)`). Use `Text(value, format:)`.
- Static member lookup: `.circle`, not `Circle()`; `.borderedProminent`, not `BorderedProminentButtonStyle()`.
- No GCD (`DispatchQueue.main.async()`). Use Swift concurrency.
- User-input text filter: `localizedStandardContains()`, not `contains()`.
- No force unwrap/force try unless unrecoverable.
- No legacy Formatter (`DateFormatter`, `NumberFormatter`, `MeasurementFormatter`). Use FormatStyle: `.formatted(date:time:)`, `Date(_, strategy: .iso8601)`, `.formatted(.number)`.
- Server calls: `Get` + JellyfinAPI: `client.send(Paths....).value`. `ItemActions` wraps favorite, played, next-episode writes.
- Tokens in `KeychainStore`. Never log tokens or commit secrets.

## SwiftUI

- Type tokens: `Pelagica/TV/UI/Style/PelagicaTypography.swift`. No `.font(.system(size:))` in views. tvOS 26 has no user text-size setting; tokens hold 10-foot scale. Font edits only there.
- Spacing: `LayoutSpacing` tokens in `Pelagica/TV/UI/Style/LayoutSpacing.swift`. No numeric padding/spacing. Only computed inset: `lineWidth / 2` border.
- No computed view properties. New `View` structs in own files. Small bodies. State/data reads in child that uses them. Splitting does not stop parent body work.
- `foregroundStyle()` not `foregroundColor()`. `clipShape(.rect(cornerRadius:))` not `cornerRadius()`. `Tab` API not `tabItem()`.
- No `ObservableObject`; use `@Observable`.
- No one-parameter `onChange()`; use two-param or zero-param.
- No `onTapGesture()` unless tap location/count needed; else `Button`.
- No `Task.sleep(nanoseconds:)`; use `Task.sleep(for:)`.
- No `UIScreen.main.bounds`.
- `navigationDestination(for:)`; `NavigationStack`, not `NavigationView`.
- Image button specifies text: `Button("Tap me", systemImage: "plus", action:)`.
- Render SwiftUI with `ImageRenderer`, not `UIGraphicsImageRenderer`.
- No `fontWeight()` without good reason. Bold: `bold()`, not `fontWeight(.bold)`.
- No `GeometryReader` if `containerRelativeFrame()`/`visualEffect()` works. `HomeTabView.heroLayout` keeps it: `onGeometryChange` gave zero size on first layout and hid hero. Check first layout before replacing.
- `ForEach(x.enumerated(), id: \.element.id)`, not `Array(...)`.
- Hide scroll indicators with `.scrollIndicators(.hidden)`, not `showsIndicators: false`.
- Newest ScrollView APIs (`ScrollPosition`, `defaultScrollAnchor`); avoid old `ScrollViewReader`.
- View logic in view models, testable.
- Avoid `AnyView` unless required. No UIKit colors in SwiftUI.
- Visible text in `Strings` (`Pelagica/Shared/Services/Strings.swift`) and `DetailStrings`. No `Localizable.xcstrings` yet.

## SwiftUI perf

- Measure first (Instruments: SwiftUI, Time Profiler, Allocations). No guessed caches/splits.
- `let` for fixed values. `@State` only owned state; no derived values/caches.
- Stable unique model IDs for ForEach/List/lazy stacks/focus/diff. No `UUID()`, random, indices for changing data. No `.id(...)` unless reset wanted.
- Lazy containers for long/data-driven scroll; stacks for small groups. On tvOS check focus movement, restoration, row state off-screen.
- Cheap focus changes. No network load/screen rebuild per focus move. Debounce and cancel stale work.
- No heavy work in `body` (sort, filter, disk, network, image). Move to model/task/hook. No debug `print` in `body`.
- Remote art: NukeUI `LazyImage` + `ArtworkImage.request(for:)`. No `AsyncImage`. Request drawn size. Shared `ImagePipeline`; no new image cache.

## Architecture

- `Pelagica/Shared`: Models, State, ViewModels, Services, Player, Mirror, Navigation, Resources.
- `Pelagica/TV/UI` feature folders: Home, ItemDetail, Player, Library, Favorites, Search, PersonDetail, Settings, Auth, Main, Style, Components.
- `AppState` owns `JellyfinClient`, profiles, `MirrorCoordinator`, `RemoteControlService`, `KeychainStore`.
- No SwiftData. Per-profile GRDB SQLite mirror (`MirrorDatabase`, `MirrorCoordinator`, `MirrorSyncEngine`, `MirrorDatabaseSchema`) + `UserDefaults` + Keychain. Read mirror first; fallback server/shelf cache.
- Favorite/watch change: update mirror with `markLocalUserData`, call `notifyWatchStateChanged()`.
- Playback: `PlaybackSession` + `PlayerEngineController` on `AetherEngine`. `PlaybackSession` reports progress.

## Structure/workflow

- `project.yml` source of truth. Run `bash tools/generate-project.sh` after add/remove Swift files. `Pelagica.xcodeproj/` generated, ignored; never commit.
- Feature-based folders; consistent structure.
- Top-level types in own files named after type. Large extensions: `Type+Feature.swift`. Small nested helpers stay in owner.
- Unit tests core logic in `PelagicaTests/` with Swift Testing (`@Suite`, `@Test`, `#expect`, `#require`). Network: `URLProtocol` mock, like `ItemActionsTests`.
- UI tests only when unit tests impossible.
- Comment as needed, esp. mirror sync, caching, tvOS exceptions.
- `docs/agents-violations.md` records audit + justified tvOS exceptions. Update when adding exception.

## Build/deploy

- Build + deploy after change to booted tvOS simulator in Device Hub.
- `LazyState` is a macro package. Xcode asks to trust it on first use. For command-line builds, add `-skipMacroValidation` to `xcodebuild`.
- Commands from root:

```bash
xcodebuild -project Pelagica.xcodeproj -scheme Pelagica \
  -destination 'generic/platform=tvOS Simulator' \
  build CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES

APP_PATH=$(xcodebuild -project Pelagica.xcodeproj -scheme Pelagica \
  -destination 'generic/platform=tvOS Simulator' \
  -showBuildSettings CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES 2>/dev/null | \
  awk '/ BUILT_PRODUCTS_DIR = /{dir=$3} / FULL_PRODUCT_NAME = /{name=$3} END{print dir"/"name}')

xcrun simctl terminate booted app.pelagica.atv.Pelagica 2>/dev/null || true
xcrun simctl install booted "$APP_PATH"
xcrun simctl launch booted app.pelagica.atv.Pelagica
```

- Confirm booted simulator: `xcrun simctl list devices booted`.
- No simulator screenshots/videos unless user asks.
- arm64-only avoids link error from arm64-only `libdovi.a`.

## Git

- If installed, SwiftLint: `swiftlint lint Pelagica PelagicaTests`. No warnings/errors before commit.
- Conventional Commits: `fix:`, `refactor:`, `test:`, `docs:`.
- Never commit build output, derived data, secrets.

## Xcode MCP

Prefer if configured:

- `DocumentationSearch` — verify API before code
- `BuildProject` — build after change
- `GetBuildLog` — inspect errors/warnings
- `RenderPreview` — verify SwiftUI in Previews
- `XcodeListNavigatorIssues` — check Issue Navigator
- `ExecuteSnippet` — test snippet in source file context
- `XcodeRead`, `XcodeWrite`, `XcodeUpdate` — for Xcode project files over generic tools
