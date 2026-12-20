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
- `DeepLink` unwraps path IDs with `guard let`; `MirrorJSON` uses `TimeZone(secondsFromGMT: 0) ?? .gmt`.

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

### 12. `onTapGesture` used for plain actions

- Rule: use `onTapGesture` only when tap location or tap count is needed. Otherwise use `Button`.
- `Pelagica/TV/UI/Home/HomeHeroView.swift:291`
- `Pelagica/TV/UI/Home/HomeRowCards.swift:62`, `:203`, `:350`
- `Pelagica/TV/UI/ItemDetail/EpisodeArtworkCard.swift:183`
- `Pelagica/TV/UI/ItemDetail/ItemDetailEpisodesSection.swift:218`
- `Pelagica/TV/UI/ItemDetail/ItemDetailCastSection.swift:83`

### 13. Icon-only button labels

- Rule: give image buttons text alongside the image, such as `Button("Tap me", systemImage: "plus", action: ...)`.
- `Pelagica/TV/UI/Home/HomeHeroView.swift:224-246` (details, watchlist, next buttons)
- `Pelagica/TV/UI/ItemDetail/ItemDetailView.swift:338-375` (play from start, watch status, favorite buttons)
- `Pelagica/TV/UI/Settings/SettingsView.swift:240-252` (app icon buttons)
- These buttons use `accessibilityLabel`, but the visible button label is image-only.

### 14. `GeometryReader`

- Rule: avoid when newer alternatives work.
- `Pelagica/TV/UI/Player/PlayerControlsOverlay.swift:254`
- `Pelagica/TV/UI/Home/HomeHeroView.swift:156` and `:333`
- `Pelagica/TV/UI/Home/HomeTabView.swift:175`
- `Pelagica/Shared/Player/SubtitleOverlay.swift:15`
- `Pelagica/TV/UI/ItemDetail/ItemDetailView.swift:148`
- `Pelagica/TV/UI/ItemDetail/DetailProgressViews.swift:44` and `:65`
- `Pelagica/TV/UI/ItemDetail/ItemDetailBackdrop.swift:33`

### 15. `ForEach` converts `enumerated()` to an array

- Rule: prefer `ForEach(x.enumerated(), id: \.element.id)`.
- `Pelagica/TV/UI/ItemDetail/ItemDetailTrackPickers.swift:111`
- `Pelagica/TV/UI/ItemDetail/ItemDetailEpisodesSection.swift:61`
- `Pelagica/TV/UI/Home/HomeRowsView.swift:109` and `:136`
- `Pelagica/TV/UI/Favorites/FavoritesView.swift:82`

### 16. `showsIndicators: false` instead of `.scrollIndicators(.hidden)`

- `Pelagica/TV/UI/Home/HomeRowsView.swift:214`
- `Pelagica/TV/UI/Favorites/FavoritesView.swift:80`
- `Pelagica/TV/UI/ItemDetail/ItemDetailEpisodesSection.swift:59` and `:115`
- `Pelagica/TV/UI/ItemDetail/ItemDetailCastSection.swift:52`, `:157`, `:224`

### 17. `ScrollViewReader`

- Rule: prefer newer ScrollView APIs such as `ScrollPosition` and `defaultScrollAnchor`.
- `Pelagica/TV/UI/PersonDetail/PersonDetailView.swift:29`
- `Pelagica/TV/UI/ItemDetail/ItemDetailEpisodesSection.swift:114`

### 18. Computed properties build views

- Rule: move view parts into new `View` structs instead.
- `Pelagica/TV/UI/ItemDetail/ItemDetailView.swift`: `boxSetBody`, `detailBody`, `playButton`, `buttonsRow`, `playFromStartButton`, `watchStatusButton`, `favoriteButton`
- `Pelagica/TV/UI/Settings/SettingsView.swift`: `content`, `cacheSection`, `configurationNotice`, `aboutSection`, `profileSection`
- `Pelagica/TV/UI/PersonDetail/PersonDetailView.swift`: `heroSection`, `portraitImage`, `biographySheet`, `filmographySection`
- `Pelagica/TV/UI/Search/SearchTabView.swift`: `searchPrompt`, `noResultsState`
- `Pelagica/TV/UI/Library/LibraryItemsView.swift`: `filterMenu`, `emptyState`
- `Pelagica/TV/UI/Home/HomeTabView.swift`: `heroLayout`
- `Pelagica/TV/UI/ItemDetail/ItemDetailCastSection.swift`: `content`, `avatar`, `placeholder`, `labels`, `relatedContent`
- `Pelagica/TV/UI/ItemDetail/ItemDetailSummaryView.swift`: `header`, `summaryText`, `scrollingSummary`
- `Pelagica/TV/UI/Home/HomeHeroView.swift`: `ratingsLine`, `summary`
- `Pelagica/TV/UI/Home/HomeRowCards.swift`: `labels`, `artwork`
- `Pelagica/TV/UI/ItemDetail/EpisodeArtworkCard.swift`: `caption`, `artwork`
- `Pelagica/TV/UI/ItemDetail/ItemDetailHero.swift`: `summary`, `ratingsLine`, `icon`
- `Pelagica/TV/UI/Player/PlayerControlsOverlay+Actions.swift`: `header`, `transportBar`, `trackMenus`
- `Pelagica/TV/UI/Style/PelagicaStyle.swift`: `visibleText`, `realField`

### 19. Fixed font sizes instead of Dynamic Type

- Rule: do not force specific font sizes. Prefer Dynamic Type.
- 73 `.font(.system(size: ...))` uses in 25 view files.
- Examples: `PlayerControlsOverlay.swift`, `QuickConnectView.swift`, `LibraryItemsView.swift`, `FavoritesView.swift`, `SearchTabView.swift`, `ProfileSelectView.swift`, `HomeHeroView.swift`, `HomeTabView.swift`, `ItemDetailView.swift`, `PersonDetailView.swift`, `SettingsView.swift`, `LicensesView.swift`, `PelagicaTheme.swift`, `PelagicaPicker.swift`, and `PelagicaStyle.swift`.

### 20. Hard-coded padding and stack spacing

- Rule: avoid fixed values for padding and spacing unless requested.
- This is widespread across nearly all views.
- Examples: `SettingsView.swift` uses `.padding(60)` and spacing 40/34. `ItemDetailView.swift` uses `.padding(.top, 60)` and spacing 32. `HomeSeeAllView.swift` uses padding 60/40/32 and spacing 0.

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

### 25. Core logic has little unit test coverage

- Rule: write unit tests for core application logic.
- `PelagicaTests` has only `HomeFocusLogicTests.swift`.
- The 15 tests cover pure focus logic only.
- There are no tests for `MirrorSyncEngine`, `MirrorDatabase`, `LibraryItemsModel`, `HomeModel`, `ItemDetailModel`, `TrackPreferences`, `SubtitleStyleStore`, `AppState`, `DeepLink`, `PlaybackSession`, or `ItemActions`.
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
