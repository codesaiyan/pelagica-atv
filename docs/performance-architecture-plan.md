# Performance architecture plan for older Apple TV hardware

Source recommendations: "Performance Architecture — Jellyfin tvOS on Older
Hardware". Target devices: Apple TV HD (A8, 2 GB) and Apple TV 4K 1st
generation (A10X, 3 GB). This plan checks what Pelagica can adopt, what it
should defer, and what it should reject.

Current app context (from source):
- Target is tvOS 26.5 (`project.yml`). This is already above the suggested
  tvOS 18 floor. Lowering the floor would not improve performance.
- The UI is SwiftUI: `MainView` with a custom floating `TopNavBar`, custom
  hero/showcase on Home, `NavigationStack` for pages, and SwiftUI lazy grids
  and rows.
- Playback uses `AetherEngine` with a custom player surface, subtitle overlay,
  trickplay, track controls and next-episode warmup. It does not use
  `AVPlayerViewController`.
- Images use a custom pipeline: ImageIO decode/downsample in `ImageLoader`,
  `InFlight` request coalescing, `ImageMemoryCache` with a RAM-based cost
  limit, a separate image `URLSession` with a 200 MB disk cache, and
  `ArtworkPrefetcher`.
- Data uses live Jellyfin requests plus JSON files in `ShelfCache`. There is
  no SQLite mirror yet. A separate plan exists at
  `docs/jellybeam-implementation-plan.md`.
- No performance baseline or on-device frame metrics exist yet.

## 1. Recommendation-by-recommendation assessment

| Recommendation | Can Pelagica use it? | Decision and main reason |
|---|---|---|
| UIKit `UICollectionView` + compositional layout + diffable data source for Home shelves, library grids, search results, episode/cast shelves | **Partly, later.** | Feasible for one isolated surface. A full rewrite is high risk because Home has custom hero/showcase focus and transitions, and navigation is SwiftUI. Do not rewrite everything at once. Trial only the library grid if measurements show SwiftUI is the bottleneck. Defer search, cast and episode rails (small item counts). |
| Custom `UICollectionViewCell` or TVUIKit `TVPosterView` / `TVCardView` | **Only inside a UIKit trial.** | A pure UIKit poster cell is straightforward. TVUIKit is optional. On tvOS 26, Apple TV HD and 4K 1st gen have known corner and focus-shine limits with `TVPosterView`, so test bold corners/shine carefully. Custom cell with `UIImageView` + `adjustsImageWhenAncestorFocused` is the simpler first choice. |
| `UITabBarController` in sidebar mode (tvOS 18+) | **No, not for performance.** | API is available at the current 26.5 target, but the app has a deliberate custom top bar and four custom tabs. Sidebar mode changes navigation design and does not solve the main stalls. Keep the custom bar unless product design changes. |
| SwiftUI for detail, settings, onboarding, server/user switching | **Already done.** | These screens already use SwiftUI. Keep them. |
| AVKit `AVPlayerViewController` + AVFoundation | **No, not in this pass.** | The app has a working custom `AetherEngine` player with custom controls, subtitles, trickplay, track selection and next-episode warmup. Swapping to AVKit risks losing these and still needs server transcoding for unsupported formats. First fix device profiles. Revisit AVKit only if AetherEngine cannot meet hardware decode, HDR or stability requirements on target devices. |
| Nuke or a small image pipeline | **Keep the existing image pipeline.** | Pelagica already has the required pieces: server-sized requests, ImageIO downsampling, deduplication, memory/disk cache limits, prefetch. Adding Nuke would replace working code and add a dependency. Close the specific gaps listed below. |
| URLSession + Swift concurrency; minimal fields; pagination; cache Home; throttle WebSocket | **Yes, phased.** | Existing networking is already async and cached at the HTTP layer, but data is still fetched per screen. The Jellybeam SQLite mirror plan is the proper fix. On the way there, trim fields, reduce repeated Home/library fetches, and keep the 1 s WebSocket debounce. |
| Rule 1: Images are the budget | **Mostly done; two gaps.** | Existing loader and cache are good. Gap 1: `ShowcaseHeroView` requests a 1920-wide backdrop and a series detail on every focused card change. Gap 2: `LibraryItemsModel` warms images with a hard-coded 280 pt width while `PelagicaTheme.posterWidth` is 260 pt, so cache keys differ. |
| Rule 2: Reuse everything | **Partly done; depends on data and future UIKit work.** | SwiftUI lists are lazy, but Home refreshes replace row arrays and row IDs can change. Use stable item IDs. UIKit work, if any, must use once-created registrations, diffable snapshots and `reconfigureItems`. |
| Rule 3: Effects are opt-in by hardware | **Yes, small and worthwhile.** | Current live materials: `TopNavBar` `.ultraThinMaterial`, `PlayerControlsOverlay` `.ultraThinMaterial`, `RemoteMessageOverlay` `.regularMaterial`. Also a large radius-40 shadow in `PersonDetailView`, and a small shadow on hero pills. Add a single hardware check for `AppleTV5,3` and `AppleTV6,2` and use solid dark fills/no large shadows there. |
| Rule 4: Focus changes must be cheap | **Not compliant today; high-priority fix.** | Moving focus across cards changes `showcaseItem`, creating a new `ShowcaseHeroView` body with a new backdrop request (1920 wide), logo request and `.task` fetch of series metadata. It also applies `.id(item.id)` and a transition. This is a network/image/state hit on every focus step. Debounce metadata, cache series info, prefetch/cancel images and avoid full-page invalidation. |
| Rule 5: Fetch less | **Partly done; needs the data plan.** | Home has a JSON shelf cache, library pages 48 at a time, search hints limit 25, and WebSocket updates debounce 1 s. Weak spots: every Home load fetches multiple sections in parallel; `.inProgress` library filter fetches all resumable and played episodes to build IDs; no local library mirror. Use the SQLite mirror plan and add server-side filtering instead of fetching full ID lists. |
| Rule 6: Playback negotiates per device | **Yes; high-priority fix.** | `PlaybackSession.deviceProfile` is one static profile for all hardware. It allows many containers to direct play, sets a 200 Mbps cap and does not declare device-specific resolution, codec, HDR or Dolby Vision limits. Split it by hardware tier and verify against `AetherEngine` capabilities. |
| Rule 7: Measure on the slow box | **Yes; prerequisite.** | No baseline exists. Measure on real Apple TV HD and 4K 1st gen with Instruments or debug-only signposts. Do not claim 60fps or choose a UIKit rewrite without this data. |

## 2. Main findings to fix first

1. **Showcase focus is the biggest cheap-focus violation.**
   `ShowcaseHeroView` changes backdrop, logo, series fetch and animation for
   every focused card. Fix before any UIKit rewrite:
   - Debounce showcase item changes (about 150–250 ms after focus settles) or
     update only when focus stops.
   - Keep the old backdrop until the new image is ready; cancel stale loads.
   - Do not fetch the series detail on every focus move. Cache series
     metadata per item or carry it from the mirror/series request.
   - Prefetch the visible row's backdrops at a size actually drawn; do not
     request 1920 pixels for a two-thirds-width panel if a smaller image is
     enough.
   - Avoid `.id(item.id)` transitions that rebuild the whole showcase header
     on focus moves.

2. **The device profile is too broad for older hardware.**
   Use per-model capability data:
   - Apple TV HD: max 1080p, H.264 video decode, no 4K/HEVC hardware path,
     no HDR/Dolby Vision.
   - Apple TV 4K 1st gen: 4K HEVC Main 10, HDR10/Dolby Vision support as
     exposed by the engine; no newer AV1/HDR10+ assumptions.
   - Apple TV 4K 2nd gen and later: separate profile with their capabilities.
   - Add accurate audio codec/channel limits and subtitle methods. Keep
     server transcode fallback.
   - Verify profile fields against the Jellyfin server and common test files.
     A wrong profile causes failed direct play, retry delay and unnecessary
     transcoding.

3. **Legacy hardware effects are easy to gate.**
   Add one model check for `AppleTV5,3` (Apple TV HD) and `AppleTV6,2`
   (Apple TV 4K 1st gen). On those devices:
   - replace `.ultraThinMaterial`/`.regularMaterial` with dark solid fills;
   - remove or shrink the radius-40 portrait shadow and hero pill shadow;
   - keep gradients used for static scrims and masks, but avoid animated
     gradient changes in lists;
   - keep the system focus effect as the motion source.

4. **Image pipeline gaps are small.**
   - Centralize card pixel sizes in one bucket set so Home, Library,
     See All and prefetch share cache keys. Fix the 280 vs 260 pt mismatch.
   - Make `InFlight` cancel an underlying request when all callers cancel,
     or add a visible-request priority/cancel path, so fast scrolling does
     not decode images nobody needs.
   - Add retry with a short backoff for failed art if needed; keep current
     memory budget (150–300 MB based on RAM) and 200 MB disk cache.
   - Request backdrops/episode stills at the size drawn. Check server
     honoring `maxWidth`/`maxHeight`; `ImageLoader` already caps decode.

5. **Data-layer work is already planned separately.**
   Follow `docs/jellybeam-implementation-plan.md`:
   - SQLite mirror per profile with sync, local Home/library queries and
     network fallback.
   - Local search later.
   - Keep JSON `ShelfCache` as fallback during rollout.
   This directly supports "fetch less", "focus changes must be cheap"
   and repeatable rows/cells without touching the UI first.

## 3. What to implement in phases

### Phase 0 — Baseline and decisions
- Run the app on a physical Apple TV HD and Apple TV 4K 1st gen.
- Baseline: cold launch to Home content, Home load time and request count,
  library open/scroll, focus-step latency, memory after 100+ cards, image
  decode/load time, time from Select to first frame.
- Add debug-only signposts for mirror/network, image decode and showcase
  focus. Do not add an always-on frame overlay.
- Confirm whether the product needs tvOS < 26.5. If not, keep 26.5.
- Confirm whether custom top navigation and `AetherEngine` are product
  requirements. If yes, exclude TabBar and AVKit migration.
- Exit: recorded baseline and a short list of measured bottlenecks.

### Phase 1 — Low-risk fixes (no architecture rewrite)
- Hardware capability check and solid effect fallbacks.
- Showcase debounce/cancel/cache/prefetch changes.
- Image width buckets and `InFlight` cancellation/priority fix.
- Per-device Jellyfin `DeviceProfile` tiers and playback tests.
- Trim redundant fields/requests; use server filtering for in-progress
  library items instead of fetching every played/resumable episode.
- Keep focus on stable item IDs across Home refreshes.
- Exit: baseline checks show lower focus latency, image work and memory;
  no playback regressions on both devices.

### Phase 2 — Local-first data (Jellybeam mirror plan, phases 1–3)
- Build the SQLite mirror, background sync and local Home/library queries
  from `docs/jellybeam-implementation-plan.md`.
- Switch `HomeModel` and `LibraryItemsModel` to local reads with network
  fallback.
- Keep UI in SwiftUI. Stable data IDs feed existing views.
- Exit: cached Home/library opens before network; server-down launch shows
  cached content; no duplicates or stale watch state.

### Phase 3 — UIKit evaluation spike (only if baseline justifies it)
- Prototype one surface: `LibraryItemsView` grid (or Home See All) in a
  `UIViewControllerRepresentable` or a standalone UIKit page.
- Pure UIKit custom poster cell (`UIImageView` + labels + progress) with
  system focus effect; no SwiftUI hosting per cell; test focus crossing the
  SwiftUI/UIKit boundary and push/pop navigation.
- Use compositional layout with one section and diffable data source.
  Feed it from the local mirror. Reuse cells and reconfigure progress/
  watched state without reloading the section.
- Measure against Phase 0: focus latency, jank, memory, launch/open time.
- Exit criteria:
  - measurable improvement on Apple TV HD and 4K 1st gen;
  - focus back/push works;
  - corners, shine and progress overlays look correct on both devices;
  - no regression in library navigation or layout.
- If the spike fails or gains are small, stop UIKit work there. Keep
  SwiftUI. Do not start a full Home UIKit rewrite.

### Phase 4 — UIKit Home shelves only if the grid spike succeeds
- A Home UIViewController with orthogonal compositional sections is
  possible, but the custom hero/showcase transition and focus rules make
  it the riskiest change in the app.
- Only attempt after Phase 3 proves a real gain and after mapping focus
  restoration, hero-to-row transition, row peeking and mask behavior.
- Keep hero/showcase or replace as one deliberate design change, not a
  side effect of a performance task.

### Phase 5 — Optional platform migrations
- `UITabBarController` sidebar: only if the product chooses system
  navigation over the current custom bar. Not a performance fix.
- AVKit player: only if AetherEngine has measured hardware decode, HDR,
  frame pacing or stability problems. Prototype on a branch; compare
  supported formats, subtitles, trickplay and start-to-first-frame.
- Nuke: only if the current image pipeline after Phase 1 cannot meet
  measured decode/cancellation/memory needs. Current pipeline is sufficient
  for this plan.

## 4. Rules for any UIKit trial

- Keep the scope to one surface and one branch/feature flag.
- Do not use one `UIHostingController` per cell.
- Use `UICollectionViewDiffableDataSource`; apply snapshots without
  animation for data refreshes; use `reconfigureItems` for watched/progress
  changes.
- Cancel image tasks in `prepareForReuse`; never let an old image land in a
  reused cell.
- Focus must restore by item ID on return and after content refresh.
- Check rounded corners, focus shine and progress overlays on Apple TV HD
  and 4K 1st gen, not only the simulator.
- Keep SwiftUI pages for detail, settings, auth and low-density shelves.

## 5. What this plan does not promise

- It does not guarantee locked 60fps. No framework choice can guarantee
  that without measurement on the target devices.
- It does not port Rust, Compose or Android-specific image tricks.
- It does not replace working SwiftUI or AetherEngine code on principle.
- It does not require lowering the deployment target; the app already
  targets tvOS 26.5, and hardware gating still matters for effects.

## 6. Related files

- `docs/jellybeam-implementation-plan.md` — SQLite mirror and data plan.
- `docs/jellybeam-performance-analysis.md` — Jellybeam source analysis.
- `Pelagica/TV/UI/Main/MainView.swift`, `TopNavBar.swift` — navigation and
  material usage.
- `Pelagica/TV/UI/Home/ShowcaseHeroView.swift`,
  `ShowcaseRowsView.swift`, `HeroCarouselView.swift` — focus hot path.
- `Pelagica/Shared/Services/ImageCache.swift`,
  `ArtworkURL.swift`, `ArtworkPrefetcher.swift`, `HTTPCaching.swift` — image
  pipeline.
- `Pelagica/Shared/Player/PlaybackSession.swift` — device profile and
  playback resolution.
- `Pelagica/Shared/ViewModels/HomeModel.swift`,
  `LibraryItemsModel.swift`, `SearchModel.swift`, `FavoritesModel.swift` —
  data fetch paths.
