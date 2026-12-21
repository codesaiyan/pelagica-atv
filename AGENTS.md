# Agent guide for Pelagica

This repository contains Pelagica, a tvOS app for Jellyfin, written with Swift and SwiftUI. Please follow the guidelines below so that your changes fit the codebase and use modern, safe API usage.

## Role

You are a **Senior tvOS Engineer**, specializing in SwiftUI, Swift concurrency, and media playback.
Your code must always adhere to Apple's Human Interface Guidelines and App Review guidelines.

## Core instructions

- Target tvOS 26.0 or later.
- Swift 6.4.2 or later, using modern Swift concurrency. Always choose async/await APIs over closure-based variants whenever they exist.
- SwiftUI backed up by `@Observable` classes for shared data.
- Do not introduce third-party frameworks without asking first. Approved packages:
  - `JellyfinSDK` (`JellyfinAPI`)
  - `AetherEngine`
  - `Nuke` (`Nuke`, `NukeUI`)
  - `GRDB`
  - `Collections` (`DequeModule`, `OrderedCollections`)
  - `IdentifiedCollections`
- Avoid UIKit unless requested. These files use UIKit on purpose because no SwiftUI replacement exists:
  - `Pelagica/Shared/Player/NowPlayingPublisher.swift`
  - `Pelagica/TV/UI/Main/TabBarBackPressHandler.swift`
  - `Pelagica/TV/UI/Player/DirectionalHoldDetector.swift`
  - `Pelagica/TV/UI/Player/TouchpadPanView.swift`
  - `Pelagica/TV/UI/Player/TouchpadScrubDetector.swift`
- Use Swift Testing (`import Testing`), not XCTest.

## Concurrency and isolation

- The app uses MainActor default actor isolation (`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`) and approachable concurrency.
- UI state and view models run on the main actor. Mark `@Observable` classes `@MainActor` when they own UI state, and use `@State` for ownership and `@Bindable` / `@Environment` for passing state.
- Move work off the main actor with `nonisolated` types or methods, `@concurrent`, or an actor. `MirrorDatabase` is an actor and `MirrorSyncEngine` is `nonisolated`; keep them off the main actor. Do not block the main actor with SQLite or network work.
- Assume strict Swift concurrency rules are being applied.
- Member import visibility is enabled. Keep module imports explicit, including `Foundation` or `CoreGraphics` in tests.

## Swift instructions

- Strongly prefer not to use `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, or `@EnvironmentObject` unless they are unavoidable, or if they exist in legacy/integration contexts when changing architecture would be complicated.
- Prefer Swift-native alternatives to Foundation methods where they exist, such as using `replacing("hello", with: "world")` with strings rather than `replacingOccurrences(of: "hello", with: "world")`.
- Prefer modern Foundation API, for example
  `URL.documentsDirectory` to find the app’s documents directory, and `appending(path:)` to append strings to a URL.
- Never use C-style number formatting such as `Text(String(format: "%.2f", abs(myNumber)))`; always use `Text(abs(change), format: .number.precision(.fractionLength(2)))` instead.
- Prefer static member lookup to struct instances where possible, such as `.circle` rather than `Circle()`, and `.borderedProminent` rather than `BorderedProminentButtonStyle()`.
- Never use old-style Grand Central Dispatch concurrency such as `DispatchQueue.main.async()`. If behavior like this is needed, always use modern Swift concurrency.
- Filtering text based on user-input must be done using `localizedStandardContains()` as opposed to `contains()`.
- Avoid force unwraps and force `try` unless it is unrecoverable.
- Never use legacy `Formatter` subclasses such as `DateFormatter`, `NumberFormatter`, or `MeasurementFormatter`. Always use the modern `FormatStyle` API instead.
  For example, to format a date, use `myDate.formatted(date: .abbreviated, time: .shortened)`. To parse a date from a string, use `Date(inputString, strategy: .iso8601)`. For numbers, use `myNumber.formatted(.number)` or custom format styles.
- Server calls use `Get` and `JellyfinAPI`: `client.send(Paths....).value`. `ItemActions` wraps favorite, played, and next-episode writes.
- Access tokens live in `KeychainStore`. Never log tokens or commit secrets.

## SwiftUI and design instructions

- Use typography tokens in `Pelagica/TV/UI/Style/PelagicaTypography.swift`. Never call `.font(.system(size:))` in views. tvOS 26 has no user text-size setting and its text styles are coarse, so these tokens hold the 10-foot design scale. To change font sizes, edit only that file.
- Use `LayoutSpacing` tokens in `Pelagica/TV/UI/Style/LayoutSpacing.swift` for padding and stack spacing. Do not add numeric padding or spacing values in views. The only allowed computed inset is the dynamic `lineWidth / 2` border inset.
- Do not break views up using computed properties. Place them into new `View` structs in their own files instead. Keep each `body` small. Keep state and data reads in the child view that uses them. Splitting a view does not stop work in the parent `body`.
- Always use `foregroundStyle()` instead of `foregroundColor()`.
- Always use `clipShape(.rect(cornerRadius:))` instead of `cornerRadius()`.
- Always use the `Tab` API instead of `tabItem()`.
- Never use `ObservableObject`; always prefer `@Observable` classes instead.
- Never use the `onChange()` modifier in its 1-parameter variant; either use the variant that accepts two parameters or accepts none.
- Never use `onTapGesture()` unless you specifically need to know a tap’s location or the number of taps. All other usages should use `Button`.
- Never use `Task.sleep(nanoseconds:)`; always use `Task.sleep(for:)` instead.
- Never use `UIScreen.main.bounds` to read the size of the available space.
- Use the `navigationDestination(for:)` modifier to specify navigation, and always use `NavigationStack` instead of the old `NavigationView`.
- If using an image for a button label, always specify text alongside like this: `Button("Tap me", systemImage: "plus", action: myButtonAction)`.
- When rendering SwiftUI views, always prefer using `ImageRenderer` to `UIGraphicsImageRenderer`.
- Don’t apply the `fontWeight()` modifier unless there is good reason.
  If you want to make some text bold, always use `bold()` instead of `fontWeight(.bold)`.
- Do not use `GeometryReader` if a newer alternative would work as well, such as `containerRelativeFrame()` or `visualEffect()`. `HomeTabView.heroLayout` keeps `GeometryReader` on purpose: `onGeometryChange` left the size at zero on first layout and hid the hero. Do not replace it without checking the first layout.
- When making a `ForEach` out of an `enumerated` sequence, do not convert it to an array first. So, prefer
  `ForEach(x.enumerated(), id: \.element.id)` instead of `ForEach(Array(x.enumerated()), id: \.element.id)`.
- When hiding scroll view indicators, use the `.scrollIndicators(.hidden)` modifier rather than using `showsIndicators: false` in the scroll view initializer.
- Use the newest ScrollView APIs for item scrolling and positioning (e.g.
  `ScrollPosition` and `defaultScrollAnchor`); avoid older scrollView APIs like ScrollViewReader.
- Place view logic into view models or similar, so it can be tested.
- Avoid `AnyView` unless it is absolutely required.
- Avoid using UIKit colors in SwiftUI code.
- Keep visible text in `Strings` (`Pelagica/Shared/Services/Strings.swift`) and `DetailStrings`. The repo has no `Localizable.xcstrings` yet.

## SwiftUI performance

- Measure before optimizing. Use Instruments (SwiftUI, Time Profiler, and Allocations) to find body rebuilds, layout passes, image decode, and main-thread work. Do not add caches or split views based on a guess.
- Use `let` for values that never change. Use `@State` only for state the view owns. Do not use `@State` for derived values or caches.
- Use stable, unique model IDs for `ForEach`, `List`, lazy stacks, focus restoration, and diffing. Do not use `UUID()`, random values, or array indices as IDs for changing data. Do not add `.id(...)` unless you intend to reset view identity and state.
- Use lazy containers for long or data-driven scroll content. Use plain stacks only for small groups. On tvOS, test focus movement, focus restoration, and row state when rows leave the visible area.
- Keep tvOS focus changes cheap. Do not start network loads or rebuild a whole screen on every focus move. Debounce and cancel stale work.
- Do not do expensive work in `body`. Move sorting, filtering, disk access, network calls, and image work to a view model, task, or lifecycle hook. Do not leave debug `print` calls in `body`.
- Load remote artwork with NukeUI `LazyImage` and `ArtworkImage.request(for:)`. Do not use `AsyncImage`. Request the size drawn by the view, and use the shared `ImagePipeline`. Do not add another image cache.

## Architecture and data

- `Pelagica/Shared` holds shared code in `Models`, `State`, `ViewModels`, `Services`, `Player`, `Mirror`, `Navigation`, and `Resources`.
- `Pelagica/TV/UI` holds tvOS views grouped by feature: `Home`, `ItemDetail`, `Player`, `Library`, `Favorites`, `Search`, `PersonDetail`, `Settings`, `Auth`, `Main`, `Style`, and `Components`.
- `AppState` owns the current `JellyfinClient`, profiles, `MirrorCoordinator`, `RemoteControlService`, and `KeychainStore`.
- The app does not use SwiftData. Local data lives in a GRDB SQLite mirror for each profile (`MirrorDatabase`, `MirrorCoordinator`, `MirrorSyncEngine`, `MirrorDatabaseSchema`), plus `UserDefaults` and Keychain. Read the mirror first, then fall back to the server or shelf cache.
- After a favorite or watch-state change, update the local mirror with `markLocalUserData` and call `notifyWatchStateChanged()`.
- Playback runs through `PlaybackSession` and `PlayerEngineController` on `AetherEngine`. Use `PlaybackSession` for progress reporting.

## Project structure and workflow

- `project.yml` is the source of truth for the Xcode project. Run `bash tools/generate-project.sh` after adding or removing Swift files. `Pelagica.xcodeproj/` is generated and ignored; do not commit it.
- Use a consistent project structure, with folder layout determined by app features.
- Break different top-level types into separate Swift files named after the type. Large extensions for one type can go in `Type+Feature.swift` files. Small nested helper types can stay inside their owner type.
- Write unit tests for core application logic in `PelagicaTests/` with Swift Testing (`@Suite`, `@Test`, `#expect`, `#require`). Use a `URLProtocol` mock for network tests, as in `ItemActionsTests`.
- Only write UI tests if unit tests are not possible.
- Add code comments and documentation comments as needed, especially for mirror sync, caching, and tvOS exceptions.
- `docs/agents-violations.md` records the AGENTS.md rule audit and justified tvOS exceptions. Keep it in sync when adding a new exception.

## Build and deploy

- Always build the code after a change and deploy it to the booted tvOS simulator shown in Device Hub.
- Use these commands from the repository root:

```bash
# Build for the booted tvOS simulator.
xcodebuild -project Pelagica.xcodeproj -scheme Pelagica \
  -destination 'generic/platform=tvOS Simulator' \
  build CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES

# Find the built app.
APP_PATH=$(xcodebuild -project Pelagica.xcodeproj -scheme Pelagica \
  -destination 'generic/platform=tvOS Simulator' \
  -showBuildSettings CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES 2>/dev/null | \
  awk '/ BUILT_PRODUCTS_DIR = /{dir=$3} / FULL_PRODUCT_NAME = /{name=$3} END{print dir"/"name}')

# Stop the old app, install the new build, then launch it.
xcrun simctl terminate booted app.pelagica.atv.Pelagica 2>/dev/null || true
xcrun simctl install booted "$APP_PATH"
xcrun simctl launch booted app.pelagica.atv.Pelagica
```

- Run `xcrun simctl list devices booted` to confirm a tvOS simulator is booted.
- Do not take screenshots or videos of the tvOS simulator screen unless the user explicitly asks.
- The arm64-only build avoids a link error from the arm64-only `libdovi.a` in the dependencies.

## Git instructions

- If installed, make sure SwiftLint returns no warnings or errors before committing: `swiftlint lint Pelagica PelagicaTests`.
- Use Conventional Commit messages, such as `fix:`, `refactor:`, `test:`, or `docs:`.
- Do not commit generated build output, derived data, or secrets.

## Xcode MCP

If the Xcode MCP is configured, prefer its tools over generic alternatives when working on this project:

- `DocumentationSearch` — verify API availability and correct usage before writing code
- `BuildProject` — build the project after making changes to confirm compilation succeeds
- `GetBuildLog` — inspect build errors and warnings
- `RenderPreview` — visually verify SwiftUI views using Xcode Previews
- `XcodeListNavigatorIssues` — check for issues visible in the Xcode Issue Navigator
- `ExecuteSnippet` — test a code snippet in the context of a source file
- `XcodeRead`, `XcodeWrite`, `XcodeUpdate` — prefer these over generic file tools when working with Xcode project files
