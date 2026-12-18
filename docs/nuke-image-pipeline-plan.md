# Nuke image pipeline plan

Goal: replace Pelagica's custom image cache pipeline with Nuke, without
changing the look or losing the existing Jellyfin-specific safeguards.

Current app context:
- `ImageLoader` downloads with its own `URLSession`
  (`HTTPCaching.imageSession`), checks that the payload is complete
  (`ImagePayload.isComplete`), decodes with ImageIO downsampling, stores in
  `ImageMemoryCache`, and coalesces requests with `InFlight`.
- `HTTPCaching.imageSession` has its own 200 MB disk `URLCache`. API answers
  use a separate `HTTPCaching.sessionConfiguration` and 50 MB disk `URLCache`.
- `CachedAsyncImage` is the SwiftUI wrapper used by cards, hero art, logos,
  people, episodes, profiles and settings. It has `.empty`, `.success` and
  `.failure` phases and retries twice.
- Direct `ImageLoader.load` call sites are `HeroCarouselView` (backdrop),
  `PlaybackSession` (Now Playing artwork), `ItemDetailHeroSection`
  (corner-colour sample) and `ArtworkPrefetcher`.
- `ArtworkURL` and `ItemImages` already build Jellyfin URLs with image tags
  and size parameters (`fillWidth`, `fillHeight`, `maxWidth`, `maxHeight`).
  These URL builders stay.
- `SettingsView` shows custom memory-cache counters (hits, misses,
  evictions) and total disk usage.
- `project.yml` does not include Nuke yet. Target is tvOS 26.5.

## 1. Nuke shape for this app

Use `Nuke` and `NukeUI`. The app's views are SwiftUI, so use the SwiftUI
path from the docs. The pipeline, request, cache and prefetch APIs come
from `Nuke` and stay the same for every UI framework. The view API changes
by framework:

- **SwiftUI:** `LazyImage` is the primary view. It handles loading,
  cancel-on-disappear, memory-cache display and state. Use `FetchImage`
  when a custom SwiftUI view needs direct control.
- **UIKit/AppKit (future work only):** use `ImageLoader.load(url, into:
  imageView)` or `LazyImageView` in `NukeUI`. `ImageLoader` cancels the old
  load when a cell is reused. `NukeExtensions` is soft-deprecated.
- **Non-view loads:** use `ImagePipeline` or `ImageTask` directly
  (`HeroCarouselView`, `PlaybackSession`, colour sampling, prefetching).

Keep `CachedAsyncImage` as the app's wrapper so call sites do not change.
Implement it with `LazyImage` inside, and map `LazyImageState` to the
existing `CachedImagePhase` cases. Do not rewrite every view to
`LazyImage` at the same time.

Do not add UIKit views now. If the later UIKit library-grid trial happens,
use `NukeUI`'s `ImageLoader` in the cells with the same request factory and
pipeline.

Add one app-level service file, for example `ArtworkPipeline.swift`:
- configures `ImagePipeline.shared` once at app start;
- builds one `ImageRequest` shape for every URL so view loads and prefetches
  share cache keys;
- exposes a small async loader for imperative call sites;
- owns disk-cache usage and clearing.

Keep `ArtworkURL` and `ItemImages` as URL builders. Remove the custom
`ImageMemoryCache`, `ImageLoader` and `InFlight` once parity is verified.
Keep `ArtworkCorners` (move it to its own file if useful) and keep
`ImagePayload` for the completeness check.

## 2. Package setup

In `project.yml`:
```yaml
packages:
  Nuke:
    url: https://github.com/kean/Nuke
    from: 14.0.0
```
Add the target dependencies:
```yaml
- package: Nuke
  product: Nuke
- package: Nuke
  product: NukeUI
```
Then regenerate `Pelagica.xcodeproj` with `tools/generate-project.sh` and
resolve packages. Keep the root `Package.resolved` in sync with the
workspace copy. Use Nuke 14.0.0 or a later 14.x release.

Nuke 14 requires Swift 6.4 and Xcode 27.0 for the package, and supports
tvOS 16.0 and later. The local toolchain is Xcode 27.2 with Swift 6.4.2,
so it meets this requirement. The app target is tvOS 26.5 and the target
devices run tvOS 26.x. Keep the app's Swift language mode as it is unless
package resolution or the compiler reports a mismatch.

Do not add a WebP plugin, `NukeVideo`, or another Nuke product. The
`NukeUI` library is in the same package and adds no extra dependency. It
supports tvOS. Nuke's default decoder covers the formats Jellyfin sends
(JPEG, PNG, HEIF and other system-supported formats).

Nuke 14 parses animated images by default and keeps a frame pool. The
current views show still images through SwiftUI `Image`, and Jellyfin
artwork is normally still. Set `isAnimatedImageParsingEnabled = false`
unless animated artwork is needed. Thumbnail requests carry no animation
data in Nuke 14, and a processor drops image data and animation.

## 3. Pipeline configuration

Configure once before the first image view is built. Put the call in
`PelagicaApp.init()` and make the configure function safe to call more than
once from previews or tests.

Recommended initial configuration:

- **Memory cache**
  - Use one shared `ImageCache` instance exposed by the pipeline.
  - Set `costLimit` with the current RAM-based budget:
    `min(max(round(physicalMemoryGB) * 75_000_000, 150_000_000), 300_000_000)`.
    This keeps Apple TV HD at 150 MB and Apple TV 4K 1st gen at 225 MB.
  - Set `countLimit` to 250 to stop many tiny logo/profile images filling
    the cache entry list.
  - Note `entryCostLimit` defaults to `0.1`: Nuke refuses to store a single
    image larger than 10% of `costLimit` (15 MB with 150 MB, 22.5 MB with
    225 MB). A full 3840×2160 RGBA8 backdrop is about 33 MB and would not
    cache. Thumbnail decoding keeps normal artwork under the limit. If
    unsized 4K images must be cached, raise `entryCostLimit` (for example
    to `0.25`).
  - Nuke's default cost limit is 75% of a 15% physical-memory image budget,
    capped at 768 MB. The app's lower budget above is intentional.
  - Accept Nuke's memory-warning behaviour (it clears stored images) and
    its background trim (it clears most images when the app enters the
    background). The old cache trimmed to half; test re-loading after a
    memory warning.
  - `ImageCache` enforces its cost limit strictly with a CLOCK eviction
    policy, not `NSCache`-style hints.
- **Disk cache**
  - Start from `ImagePipeline.Configuration.withDataCache(
    name: "app.pelagica.atv.artwork", sizeLimit: 200 * 1024 * 1024)`.
    This helper creates the `DataCache`, replaces the default data loader,
    and disables its `URLCache` so bytes are not stored twice. Do not also
    build a separate `DataLoader`/`URLCache` for images.
  - This replaces the 200 MB image `URLCache`. Keep the separate 50 MB API
    answer `URLCache` for Jellyfin metadata.
  - Use `DataCachePolicy.automatic`. Nuke docs recommend it: it stores
    original data for requests without processors and processed images for
    requests with processors. With our current thumbnail-only requests it
    stores original data. Jellyfin tag URLs are immutable, so an aggressive
    data cache is safe for them. Check every image URL still carries its
    image tag; untagged profile or user art can go stale if the tag changes.
  - `DataCache` writes are staged in memory (up to 16 MB) and flushed to
    disk later; writes do not block the caller. Cache reads from disk are
    synchronous; never call disk-cache read APIs on the main thread.
  - Nuke's `ImagePipeline.shared` default has no `DataCache`; it only uses
    `DataLoader`'s `URLCache`. The configured pipeline must own `DataCache`
    explicitly.
- **Data loader**
  - Use the data loader that `withDataCache(name:sizeLimit:)` creates. If
    a custom session is needed later, use a `URLSessionConfiguration` with
    `urlCache = nil`, normal timeout, and `waitsForConnectivity` if desired.
  - Use Nuke's defaults: 6 concurrent data-loading tasks, 2 decoding, 2
    processing, 2 decompressing and 1 encoding; low-priority requests use
    at most 3 of the 6 loading slots. Do not copy the old 8-connection
    setting.
  - Confirm every image URL includes `api_key` (`queryAPIKey: true`) or that
    no image requires Jellyfin session headers/cookies. If an image needs
    auth headers, use `ImagePipeline.Delegate.willLoadData(for:urlRequest:pipeline:)`
    to add them instead of a custom networking stack.
  - Keep Nuke's default HTTP status validation (2xx only).
- **Decode and concurrency**
  - Keep `isTaskCoalescingEnabled = true` (the default). This replaces
    `InFlight` and cancels underlying work when all subscribers cancel.
  - Do not set `isRateLimiterEnabled`; Nuke 14 removed the rate limiter
    and the setting does nothing. The data-loading queue orders requests
    by priority and cancels pending work.
  - Keep progressive decoding off. Keep background decompression on;
    `isUsingPrepareForDisplay` is enabled by default in Nuke 14 and uses
    `preparingForDisplay()` on tvOS. Keep the default and verify the result.
  - Keep Nuke's default task queues. `ImagePipeline.Configuration` uses
    `TaskQueue` (not `OperationQueue`); queues are shared when a
    configuration is copied. Start from a fresh `Configuration()`. Use
    `maxConcurrentTaskCount`, not the removed `maxConcurrentOperationCount`.
    In Nuke 14, the decoding queue has 2 slots, and low-priority requests
    use at most 3 of the 6 loading slots.
  - Keep `maximumResponseDataSize` at its default (10% of physical memory,
    capped at 200 MB); it protects the app from a huge unexpected response.
- **Jellyfin partial-payload safeguard**
  - Jellyfin can serve a resized image while its file is still being
    written. `ImagePayload.isComplete` detects the missing end marker.
  - Do not port this into a custom data loader that buffers every chunk.
    Use a small `ImageDecoding` wrapper around `ImageDecoders.Default`,
    selected through `Configuration.makeImageDecoder` (or the decoder
    registry). When `context.isCompleted` is true, check
    `ImagePayload.isComplete(context.data)` and throw a decoding error if
    it is false. Delegate to `ImageDecoders.Default(context:)` so
    thumbnail decoding, scale and supported formats stay unchanged. Do not
    declare `isAsynchronous`; Nuke 14 removed it and runs every decode on
    `imageDecodingQueue`. Two decodes can run at once, so the wrapper must
    not share mutable state between instances.
  - Add an `ImagePipeline.Delegate` method `willCache(data:image:for:pipeline:) async -> Data?`
    that returns `nil` for incomplete data, so bad bytes never enter
    `DataCache`. In Nuke 14 this method is async and runs on
    `@ImagePipelineActor`.
  - Keep the two-attempt retry behaviour in the view/loader wrapper for
    failed or incomplete downloads. Add a test with a truncated JPEG and
    PNG through the real pipeline.
  - Nuke's default decoder must still handle `ImageRequest.ThumbnailOptions`
    when the completeness wrapper is used.
- **Diagnostics**
  - Use Nuke's built-in diagnostics for verification before writing any
    custom counters. Launch with `NUKE_DIAGNOSTICS_LOG=1` to log every
    finished task (source, cache type, size, duration, failure reason).
    `ImagePipeline.shared.diagnostics.snapshot()` shows active tasks and
    queue occupancy without enabling metrics.
  - Set `isDiagnosticsEnabled = true` only in debug/testing to inspect
    `ImageTask.Metrics`; signposts go to `signpostLog` while diagnostics
    are on. Nuke 14 removed `isSignpostLoggingEnabled` in favour of
    `isDiagnosticsEnabled` and `signpostLog`. Do not ship diagnostics
    enabled by default.

## 4. One request factory

Create one factory, for example:
```swift
enum ArtworkRequest {
    static func request(
        url: URL,
        priority: ImageRequest.Priority = .normal
    ) -> ImageRequest
}
```
Implementation rules:
- Derive the target pixel size from the existing URL parameters:
  `fillWidth`/`fillHeight`/`maxWidth`/`maxHeight` (use the same maximum
  value as the old `ImageLoader.requestedSize`).
- When a pixel size is available, set
  `ImageRequest.thumbnail = ImageRequest.ThumbnailOptions(maxPixelSize: size)`.
  This is important because the server can ignore size parameters and send
  a full 4K backdrop. Nuke docs say `ImageProcessors.Resize` decodes the
  whole image first except for JPEG, while thumbnail options use ImageIO
  at the target size and can be up to 4x faster for high-resolution images.
  Match the old ImageLoader's options where useful
  (`createThumbnailFromImageAlways`, `createThumbnailWithTransform`,
  `shouldCacheImmediately`).
- Use the same factory for `CachedAsyncImage`, imperative loads and
  `ArtworkPrefetcher`. Nuke's cache key includes processors and thumbnail
  options. A view and prefetcher that disagree on either load the image
  twice and do not share a cache entry.
- Let view requests use `.normal` priority. Let the prefetcher use Nuke's
  default `.low` priority.
- Add a small helper to fetch a tiny thumbnail for operations that only need
  colors, such as `ArtworkCorners`.

## 5. Call-site migration

### `CachedAsyncImage`
- Keep its public API (`url`, `content(phase)`) and phase states so none of
  the views need to change.
- Implement the body with `NukeUI.LazyImage(request:)` and its content
  closure. Build the request with the factory. Map `LazyImageState`:
  `state.image` to `.success`, `state.error != nil` to `.failure`, and
  otherwise `.empty`.
- `LazyImage` handles loading, memory-cache display, task sharing and
  cancel-on-disappear. Do not add a manual memory-cache lookup in `init`.
- Keep the current two retries for real failures. Use `onCompletion` to
  count a failure and rebuild `LazyImage` with an attempt key. Do not retry
  an expected `.cancelled` error; `LazyImage` restarts when the view appears
  again.
- Remove the custom `@State phase`, `@State attempt` load task and in-flight
  dictionary. Nuke coalesces equal requests, adjusts priority to the highest
  subscriber, and cancels underlying work only when all subscribers cancel.

### Imperative loads
- `HeroCarouselView`: replace `ImageLoader.load(url)` with the shared async
  helper. Keep the held old backdrop and crossfade behavior.
- `ShowcaseHeroView`: backdrop and logo already use `CachedAsyncImage`;
  they migrate automatically. The separate series-detail request is not
  part of the image pipeline.
- `PlaybackSession.loadNowPlayingArtwork`: use the shared helper with the
  640×960 poster request. Keep the off-main load before
  `setNowPlayingArtwork`.
- `ItemDetailHeroSection.sampleColors`: use the shared helper for the
  sampled URL, or request a tiny thumbnail (for example maxPixelSize 64)
  because only four corner colors are needed. Keep `ArtworkCorners`.
- `ProfileSelectView`, `Search`, settings, people, episode and detail views:
  only use `CachedAsyncImage`; no call-site changes expected.

### `ArtworkPrefetcher`
- Replace `PrefetchGate` and the loop calling `ImageLoader.load` with Nuke
  `ImagePrefetcher`. Nuke recommends one prefetcher per screen; since
  `LibraryItemsModel` owns the prefetch trigger, give that screen/model an
  owned prefetcher (or keep a small service that exposes it) and stop it
  when the screen disappears.
- Build requests with the same factory, from the same URLs and thumbnail
  options the cards will request. Keep the head-of-row cap (10) and the
  half-budget limit.
- Nuke prefetcher requests use `.low` priority by default. Pause it while
  the player is active (`isPaused`). Stop old requests when a new row is
  submitted so stale work is not kept.
  - Use normal memory and disk prefetch first. `ImagePrefetcher.Destination.diskCache`
    is an option later if prefetch decoding causes trouble; it prefetches
    without decoding and stores in both caches, but it is incompatible
    with `.storeEncodedImages` and with `.automatic` for requests that
    have processors. Thumbnail-only requests avoid that conflict.
- Use `ImageCache.shared.costLimit` for the budget calculation instead of
  `ImageMemoryCache.costLimit`.
- Let Nuke handle deduplication, priority adjustment and cancellation.

### `HTTPCaching`
- Remove `imageSession`, `imageMemory`, `imageDisk` and the image
  `URLCache`.
- Keep the API answer `sessionConfiguration` and its 50 MB disk cache.
- `diskUsage` returns the API answer cache usage plus Nuke's data cache
  usage. Measure the Nuke cache directory/cache API off the main thread;
  avoid blocking cache reads on the main thread.
  - `clearAll()` clears API `URLCache`, Nuke memory cache and Nuke data cache,
    for example with `ImagePipeline.shared.cache.removeAll()`. That cache API
    does not clear `URLCache`, so the API cache still needs its own clear.
    Ensure sign-out and Settings "Clear" still clear all artwork.
- Nuke has no separate `image_lru`-style table; images live only in its
  memory and data caches.
- Ensure clearing does not touch the player's active session or API cache
  incorrectly.

### Settings
- Replace the custom hit/miss/eviction counters in `SettingsView`. Nuke
  does not expose the same counters by default.
- Show disk usage from `HTTPCaching.diskUsage` and, if useful, Nuke memory
  cache count/cost. `ImagePipeline.shared.diagnostics.snapshot()` can show
  memory usage and active tasks in debugging, but do not build a permanent
  metrics layer just for this label.
- Keep the "Clear" action and refresh the size after clearing.

## 6. Files to add, change and remove

Expected additions:
- `Pelagica/Shared/Services/ArtworkPipeline.swift` — configuration, request
  factory, async helper, cache usage/clear.
- A completeness-checking `ImageDecoding` wrapper and a small
  `ImagePipeline.Delegate` that blocks incomplete data from the cache
  (inside the same file or next to `ImagePayload.swift`).
- Tests for request sizing/cache keys, completeness rejection and cache
  clearing if the test target is added.

Expected changes:
- `Pelagica/TV/App/PelagicaApp.swift` — configure Nuke at startup.
- `Pelagica/TV/UI/Components/CachedAsyncImage.swift` — use Nuke pipeline.
- `Pelagica/TV/UI/Home/HeroCarouselView.swift`.
- `Pelagica/TV/UI/Home/ShowcaseHeroView.swift` (only if needed; it already
  uses `CachedAsyncImage`).
- `Pelagica/Shared/Player/PlaybackSession.swift`.
- `Pelagica/TV/UI/ItemDetail/ItemDetailHeroSection.swift`.
- `Pelagica/Shared/Services/ArtworkPrefetcher.swift`.
- `Pelagica/Shared/Services/HTTPCaching.swift`.
- `Pelagica/TV/UI/Settings/SettingsView.swift`.
- `Pelagica/Shared/Services/ArtworkURL.swift` and `ItemImages.swift` —
  only comments/helpers if needed for URL sizing; keep URL behavior.
- `project.yml`, `Package.resolved`.

Expected removals after migration:
- `ImageMemoryCache`, `ImageLoader` and `InFlight` in
  `Pelagica/Shared/Services/ImageCache.swift`.
- The image `URLCache` in `HTTPCaching.swift`.
- Move `ArtworkCorners` to its own file before deleting `ImageCache.swift`.
- Update comments that mention `ImageLoader` in `ArtworkURL.swift`.
- Keep `ImagePayload.swift`; it is still needed for the server race check.

## 7. Migration order

1. **Add dependency and pipeline config.** Add Nuke, write
   `ArtworkPipeline`, configure the pipeline in `PelagicaApp.init()`, build
   for tvOS. Keep old pipeline code compiling while call sites migrate.
2. **Migrate `CachedAsyncImage`.** Switch its internal loader to Nuke and
   verify all cards, hero art, logos, details, people, episodes, profiles
   and settings still draw. Keep the old `ImageLoader` temporarily for
   imperative call sites.
3. **Migrate imperative call sites and prefetcher.** Move
   `HeroCarouselView`, `PlaybackSession`,
   `ItemDetailHeroSection` and `ArtworkPrefetcher`. Remove the custom
   in-flight/pipeline code.
4. **Update storage, settings and clearing.** Remove the image `URLCache`,
   add Nuke cache clearing/usage, update `SettingsView`, sign-out and cache
   clear paths.
5. **Remove dead custom files/code.** Delete the old cache classes after no
   call sites remain. Build and run on both target Apple TVs.

## 8. Functional checklist

No performance testing is required. Check that the app works:

- Build for tvOS simulator.
- Check Home poster cards, Continue Watching, hero carousel backdrop and
  logo, showcase backdrop/logo, library grid, detail backdrop/logo/people/
  episodes, profiles, settings and Now Playing artwork.
- Confirm `ImageRequest.ThumbnailOptions` is present on sized requests.
- Confirm prefetch requests use the same request as visible cards.
- Test a truncated JPEG/PNG from the server race: it must fail, retry, and
  not poison the data cache.
- Test memory warning, app background/foreground, sign-out and Settings
  "Clear": caches clear and artwork reloads.
- `NUKE_DIAGNOSTICS_LOG=1` is available for debugging if an image fails. It
  is not part of the implementation.

## 9. Nuke documentation check summary

Checked against the Nuke documentation and the Nuke 14 release notes and
migration guide. The published documentation site still shows some 13.x
API. The plan uses the Nuke 14 API.
- Minimum requirements: Nuke 14 uses Swift 6.4/Xcode 27.0 and supports
  tvOS 16+. The local Xcode 27.2/Swift 6.4.2 toolchain meets this.
- Three cache layers: memory `ImageCache`, optional disk `DataCache`, and
  HTTP `URLCache`. `withDataCache` disables `URLCache` and handles the
  data-loader configuration.
- `ImageCache` has a strict cost limit, uses CLOCK/LRU approximation, and
  automatically evicts on memory warnings and when entering background.
- `DataCache` writes are staged and non-blocking; disk reads are
  synchronous and must stay off the main thread.
- `ImagePipeline.Configuration` queues are `TaskQueue` objects with
  defaults: loading 6, decoding 2, processing 2, decompressing 2, encoding 1.
  `TaskQueue.maxConcurrentTaskCount` replaces the old operation name.
- `isUsingPrepareForDisplay` is enabled by default in Nuke 14.
- Nuke 14 removed the rate limiter; `isRateLimiterEnabled` does nothing.
- Nuke 14 removed `isSignpostLoggingEnabled`; use `isDiagnosticsEnabled`
  and `signpostLog`.
- `ImagePipeline.Delegate.willCache` is async and returns `Data?`.
- `ImageDecoding.isAsynchronous` is removed; every decode uses
  `imageDecodingQueue` (2 slots by default).
- `DataCache.flush()` and `DataCache.sweep()` are async; `DataCache.queue`
  and `flush(for:)` are removed.
- Nuke 14 parses animated images by default; set
  `isAnimatedImageParsingEnabled = false` if the app has no animation.
  Decoded animation frames use a separate frame pool (up to 5% of memory,
  capped at 128 MB). Thumbnail requests carry no animation data.
- `ImagePipeline.Error`, `ImageDecodingError` and other error enums are
  nonexhaustive; switches need `@unknown default`.
- `isTaskCoalescingEnabled` is on by default and cancels shared work only
  when all subscribers cancel.
- Coalescing and cache keys include processors and thumbnail options; views
  and prefetchers must use the same request.
- Resolution uses `ImageRequest.ThumbnailOptions(maxPixelSize:)` for
  memory-efficient target-size decoding; `ImageProcessors.Resize` decodes
  the whole image first except for JPEG.
- Diagnostics: `diagnostics.snapshot()`, `isDiagnosticsEnabled`,
  `isDiagnosticsLoggingEnabled`, `signpostLog`, `ImageTask.metrics` and the
  `NUKE_DIAGNOSTICS_LOG` environment variable.
- `ImagePipeline.Cache` provides memory/disk cache lookup and removal; use
  its memory-only API for synchronous UI initialization and avoid disk
  reads on the main thread.
- `ImagePipeline.Delegate` provides request interception, custom decoder
  selection, cache write interception and metrics hooks.
- `ImagePrefetcher` is low priority by default, supports pause/stop and a
  disk-cache-only destination to reduce CPU/memory. In Nuke 14 its
  requests can use at most 3 low-priority loading slots.
- Nuke recommends using one image-loading framework and not keeping two
  competing caches. The old custom pipeline must be removed.
- Nuke 14 supports native formats through `ImageDecoders.Default`; custom
  decoders are registered for extra formats. Keep the completeness wrapper
  delegating to the default decoder so all supported formats still work.
- `ImageCache.entryCostLimit` is `0.1` by default; an image larger than
  10% of `costLimit` is rejected. `ImageCache.defaultCostLimit` is 75% of
  the 15% physical-memory image budget, capped at 768 MB.
- `withDataCache(name:sizeLimit:)` creates a data-backed configuration and
  disables `URLCache`; the default `ImagePipeline.shared` has no data cache.
- `ImagePrefetcher.Destination.diskCache` is incompatible with
  `.storeEncodedImages` and with `.automatic` for processed requests.
- `ImagePipeline.Cache.removeAll()` clears the pipeline caches only; clear
  the separate API `URLCache` yourself.
- All 1313 DocC index entries were reviewed. Eight comparison-operator
  pages for `ImageRequest.Priority` return 404 on the docs site; the parent
  enum page covers its `Comparable` conformance and priority order.

## 10. Risks and decisions

- **Server ignores image resize parameters:** retain thumbnail decoding in
  every image request; `ImageProcessors.Resize` alone is not enough.
- **Partial Jellyfin payloads:** retain `ImagePayload.isComplete`; ensure
  incomplete data is rejected before caching and retried. Use the Nuke 14
  async `willCache` signature.
- **Cache semantics change:** Nuke `DataCache` ignores HTTP cache control.
  This is fine for tagged Jellyfin image URLs. Audit untagged URLs, such as
  profile/user art, before relying on it.
- **Memory warning behavior:** Nuke clears cached images on memory warning;
  the old cache trimmed to half. Accept and test, or implement a custom
  `ImageCaching` cache only if the reload cost is a real problem.
- **Settings counters:** hit/miss/eviction stats disappear unless replaced
  with Nuke task metrics. Keep the Settings text simple.
- **Do not add custom processors now:** keep the change small. Revisit
  custom image filters only if a screen needs them.
- **UI framework path:** core Nuke is the same for all apps, but the view
  layer is not. Use `LazyImage`/`FetchImage` in SwiftUI and `ImageLoader`/
  `LazyImageView` in UIKit. `NukeExtensions` is soft-deprecated. This app
  is SwiftUI today. Keep the NukeUI dependency so a future UIKit grid can
  use `ImageLoader` directly.
- **Animated images:** Nuke 14 parses animated images and NukeUI can play
  them. This app's wrapper returns a still SwiftUI `Image` from
  `LazyImageState.image`. Set `isAnimatedImageParsingEnabled = false` if no
  artwork is animated. If animated art matters, use `AnimatedImage` or
  handle the animation separately.
- **No change to URL builders or Jellyfin auth:** keep
  `queryAPIKey: true` and all current artwork URLs. If a URL relies on
  session headers, use `ImagePipeline.Delegate.willLoadData` or a matching
  data-loader session; do not assume cookies carry over.
- **Debug diagnostics leak tokens:** `ImageTask.Metrics` and full debug
  records can include full URLs and query strings. Enable diagnostics only
  in debug/testing and do not log them in production.
