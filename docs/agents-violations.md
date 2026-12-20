# AGENTS.md Violation Audit

Audit date: 2026-12-19
Source rules: [`AGENTS.md`](../AGENTS.md)
Scope: `project.yml`, `Pelagica/`, and `PelagicaTests/`

This document lists places where the current code does not follow the repository rules. Some entries are clear violations. Others are marked as possible or justified exceptions for tvOS features.

## Project and architecture

### 1. Swift language version (resolved)

- `project.yml` sets `SWIFT_VERSION: "6.4.2"`.

### 2. Shared state uses `ObservableObject` instead of `@Observable` (resolved)

- All shared state classes now use `@Observable`.
- Views use `@State`, `@Bindable`, and `@Environment`, with `.environment(...)` injection.
- No `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, or `@EnvironmentObject` remains in `Pelagica/`.

### 3. UIKit is used in 5 files (justified tvOS exceptions)

- Rule: avoid UIKit unless requested.
- Remaining files:
  - `TV/UI/Player/DirectionalHoldDetector.swift`
  - `TV/UI/Player/TouchpadScrubDetector.swift`
  - `TV/UI/Main/TabBarBackPressHandler.swift`
  - `TV/UI/Settings/SettingsView.swift`
  - `Shared/Player/NowPlayingPublisher.swift`
- Each remaining use has no SwiftUI replacement: remote hold gestures, touchpad scrubbing, Menu button interception, alternate app icons, Now Playing artwork and the playback idle timer.
- SwiftUI/NukeUI replacements were used for artwork, licenses, display scale, line-height layout and artwork color rendering.

## Swift and Foundation

### 4. C-style number formatting (resolved)

- Replaced all `String(format:)` calls with `FormatStyle` and string interpolation.
- Durations use `Duration.TimeFormatStyle`; bitrates and ratings use `.number.precision(...)`.

### 5. Legacy formatter subclasses (resolved)

- Replaced `DateFormatter` calls with `Date.FormatStyle`.
- Replaced `ByteCountFormatter` calls with `.byteCount(style: .file)`.

### 6. Force unwraps (resolved)

- Replaced the listed force unwraps with optional binding and fallback values.
- `MirrorJSON` uses `TimeZone(secondsFromGMT: 0) ?? .gmt`.

### 7. Legacy string replacement (resolved)

- Replaced `replacingOccurrences(of:with:)` with `replacing(_:with:)`.

### 8. Older Foundation URL APIs (resolved)

- Replaced `FileManager.default.urls(...)`, `NSTemporaryDirectory()`, and `appendingPathComponent(...)` with `URL.cachesDirectory` and `appending(path:directoryHint:)`.

### 9. Static member lookup (resolved)

- Replaced all `Circle()` uses with `.circle` in shape parameters and `AnyShape(.circle)` where a shape value is required.

### 10. `fontWeight()` usage (resolved)

- Replaced `.fontWeight(.medium)` with `.font(.facts.weight(.medium))`.
- Replaced the dynamic `.fontWeight(...)` in the subtitle preview with `.bold(style.isBold)`.

## SwiftUI

### 11. `foregroundColor()` instead of `foregroundStyle()` (resolved)

- `PlayerControlsOverlay` now uses `.foregroundStyle(.white)`.

### 12. `onTapGesture` used for plain actions (resolved)

- Replaced plain-action `onTapGesture` handlers with `Button` controls.
- Card buttons use `PlainActionButtonStyle` and `.focusEffectDisabled()` so tvOS does not draw a white focus plate.

### 13. Icon-only button labels (resolved)

- Hero pill buttons now show Labels with text and system images.
- Detail action buttons now show text beside their icons.
- App icon buttons now include their label text inside the button.

### 14. `GeometryReader` (one exception remains)

- Replaced container-size reads with `onGeometryChange`, `Canvas`, `containerRelativeFrame`, and known render sizes.
- `HomeTabView.heroLayout` keeps `GeometryReader`. The `onGeometryChange` version left the size at zero on first layout and hid the hero.

### 15. `ForEach` converts `enumerated()` to an array (resolved)

- Enumerated loops now pass the sequence directly to `ForEach` with `id: \.element.id`.

### 16. `showsIndicators: false` instead of `.scrollIndicators(.hidden)` (resolved)

- Replaced all `showsIndicators: false` arguments with `.scrollIndicators(.hidden)`.

### 17. `ScrollViewReader` (resolved)

- Replaced `ScrollViewReader` with `ScrollPosition` scrolling in person details and episodes.

### 18. Computed properties build views (resolved)

- Rule: move view parts into new `View` structs instead.
- Moved all listed computed view properties into `View` structs in their own files:
  - `ItemDetailView`: `boxSetBody`, `detailBody`, `playButton`, `buttonsRow`, `playFromStartButton`, `watchStatusButton`, `favoriteButton`
  - `SettingsView`: `content`, `cacheSection`, `configurationNotice`, `aboutSection`, `profileSection`
  - `PersonDetailView`: `heroSection`, `portraitImage`, `biographySheet`, `filmographySection`
  - `SearchTabView`: `searchPrompt`, `noResultsState` (shared `SearchEmptyState`)
  - `LibraryItemsView`: `filterMenu`, `emptyState`
  - `HomeTabView`: `heroLayout`
  - `ItemDetailCastSection`: `content`, `avatar`, `placeholder`, `labels`, `relatedContent`
  - `ItemDetailSummaryView`: `header`, `summaryText`, `scrollingSummary`
  - `HomeHeroView`: `ratingsLine`, `summary`
  - `HomeRowCards`: `labels`, `artwork`
  - `EpisodeArtworkCard`: `caption`, `artwork`
  - `ItemDetailHero`: `summary`, `ratingsLine`, `icon`
  - `PlayerControlsOverlay+Actions`: `header`, `transportBar`, `trackMenus`
  - `PelagicaStyle`: `visibleText`, `realField`

### 19. Fixed font sizes instead of Dynamic Type (resolved with tvOS exception)

- Rule: do not force specific font sizes. Prefer Dynamic Type.
- All view font sizes now use named tokens in `Pelagica/TV/UI/Style/PelagicaTypography.swift`; no `.font(.system(size: ...))` call remains in views.
- tvOS 26 has no user text-size setting and its built-in text styles are coarse (measured on the simulator: 76, 57, 48, 38, 31, 29, 25, 23 pt). The tokens keep the 10-foot design scale. When tvOS text styles fit, only the typography file changes.

### 20. Hard-coded padding and stack spacing (resolved with tvOS exception)

- Rule: avoid fixed values for padding and spacing unless requested.
- All padding and stack spacing values now use the `LayoutSpacing` scale in `Pelagica/TV/UI/Style/LayoutSpacing.swift`; no numeric padding or spacing literals remain in views.
- tvOS is a fixed 10-foot layout, so the scale is in points. Some values moved to the nearest scale step. The only computed inset left is the dynamic `lineWidth / 2` border padding.

### 21. `UIScreen.main.scale` (resolved)

- `LibraryItemsModel` takes `displayScale`, set from `@Environment(\.displayScale)` in its views.

## Rendering and UIKit colors

### 22. `UIGraphicsImageRenderer` instead of `ImageRenderer` (resolved)

- `HeroBackdropRenderer` now renders its SwiftUI cover with `ImageRenderer`.

### 23. UIKit colors (resolved)

- `ItemDetailBackdrop` and `ArtworkCorners` now use SwiftUI `Color` and Core Graphics `CGImage`.

## File structure and tests

### 24. Multiple top-level types in one file

- Rule: break different types into separate Swift files.
- Examples:
  - `Pelagica/TV/UI/ItemDetail/ItemDetailHero.swift` — 11 types
  - `Pelagica/TV/UI/ItemDetail/ItemDetailTheme.swift` — many types and extensions
  - `Pelagica/TV/UI/ItemDetail/ItemDetailCastSection.swift` — 7 types
  - `Pelagica/TV/UI/Player/PlayerControlsOverlay.swift` — 6 types
  - `Pelagica/TV/UI/ItemDetail/DetailArtwork.swift` — 5 types
  - `Pelagica/TV/UI/ItemDetail/DetailProgressViews.swift` — 5 types
  - `Pelagica/TV/UI/ItemDetail/ItemDetailTrackPickers.swift` — 5 types
  - `Pelagica/TV/UI/Settings/SettingsView.swift` — 5 types
  - `Pelagica/Shared/Mirror/MirrorModels.swift` — 11 types
  - `Pelagica/TV/UI/ItemDetail/ItemDetailBackdrop.swift` — 4 types
  - `Pelagica/TV/UI/Favorites/FavoritesView.swift` — 3 types
  - `Pelagica/Shared/Player/PlayerEngineController.swift` — 3 types

### 25. Core logic has little unit test coverage (partially resolved)

- Rule: write unit tests for core application logic.
- `PelagicaTests` now has `SubtitleStyleTests`, `PlaybackProgressTests`, `CollectionSortingTests`, `ContinueWatchingMergeTests`, and `TrackPreferencesTests`, plus `HomeFocusLogicTests`.
- Still untested: `MirrorSyncEngine`, `MirrorDatabase`, `LibraryItemsModel`, `HomeModel`, `ItemDetailModel`, `SubtitleStyleStore`, `AppState`, `PlaybackSession`, and `ItemActions`.
- There are no UI tests. Unit tests are possible for some untested logic.

## Policy items that need confirmation

### 26. Third-party packages

- Rule: ask before adding third-party frameworks.
- `project.yml` includes `JellyfinSDK`, `AetherEngine`, `Nuke`, `GRDB`, `Collections`, and `IdentifiedCollections`.
- Repository history does not show whether all of these had approval.

## Not triggered

- No SwiftData code was found, so SwiftData rules do not apply.
- No `Localizable.xcstrings` file was found, so the string catalog rule does not apply.

## Checked and not found

No violations found for:

- `NavigationView`
- `tabItem()`
- `AnyView`
- `DispatchQueue`
- `Task.sleep(nanoseconds:)`
- `UIScreen.main.bounds`
- `cornerRadius()`
- 1-parameter `onChange`
- force `try`
- force cast
- `NumberFormatter` or `MeasurementFormatter`
- `String(format:)`, `DateFormatter`, or `ByteCountFormatter`
- `replacingOccurrences(of:with:)`
- `Circle()` or `fontWeight()`
- `FileManager.default.urls(...)`, `NSTemporaryDirectory()`, or `appendingPathComponent(...)`
- hardcoded secrets
