# Jellybeam performance analysis

Read from source at `packetinspector/jellybeam` (Android TV, Kotlin UI over a Rust
core), clone at `/tmp/jellybeam`. All numbers below are Jellybeam's own
measurements from `docs/10-perf-logging.md`, made on its reference device with a
release build. Nothing in this file was measured on an Apple TV or in Pelagica.

## 1. What it is

- Android TV client, Compose UI (`app/`).
- Rust core (`core/`) behind UniFFI: `jellyfin-api`, `media-cache`, `playback-policy`,
  `ass-render`, `seerr-api`, `app-updates`.
- `media-cache` is a SQLite mirror of the library. Browse reads never touch the network.

## 2. Data path: local only

- `homeSnapshot` builds every shelf in one FFI call (`core/ffi/src/home/classic.rs`):
  Continue Watching, Next Up, Favorites, then one Latest shelf per visible library.
  Shelf size 20 (`core/ffi/src/settings.rs:124`).
- Each row holds the columns queries need plus the whole `BaseItemDto` in a `dto BLOB`
  (`core/media-cache/src/schema.rs:28`). A detail screen starts from data it holds.
- Indexes are written for the exact queries, including partial and covering ones:
  `idx_items_browse`, `idx_items_latest_virtual`, `idx_items_latest_series`,
  `idx_items_resume_by_last_played`, `idx_items_parent_order`.
- Expensive index groups build off the launch path (`IndexGroup`), so a cold launch
  never pays for them.
- Continue Watching is a SQL predicate built from grace windows (2 min start, 10 min
  movie end, 20% cap), with a macro so the index and the query cannot drift
  (`core/media-cache/src/watch_grace.rs`).
- Reads: 4 read-only connections (WAL, `mmap_size` 128 MB, statement cache 32,
  `busy_timeout` 2000 ms).
- Measured: `ffi.homeSnapshot` 8.4 ms, `ffi.children` 6.3 ms, `ffi.views` 1.0 ms,
  `ffi.openMirror` 12.4 ms.

## 3. Write path: one writer, batched, ordered

- One read-write connection owns all writes, fed by a queue, one transaction per batch.
  It also broadcasts a change feed in commit order (`core/media-cache/src/writer.rs`).
- Sync pages of 500, id sweeps of 1000, WebSocket deltas in batches of 100
  (`core/media-cache/src/sync.rs:27`).
- Order favours what the screen shows: Resume, Next Up, Latest first, then library
  breadth. The whole walk is bounded (`MAX_SYNC_PAGES = 2000`).
- A reconcile pass compares local and server counts and heals what a delta missed.
  A library prune runs after a full walk, using that walk's id set.
- Sync pauses while the app is not in the foreground (`AppPresence` watch channel).
- The db is a disposable cache. `schema_version` in `meta`; a mismatch deletes the db and
  its WAL/SHM sidecars and rebuilds. No migrations, currently version 19.

## 4. Caches, and what is not cached

| Cache | Place | Size |
|---|---|---|
| Library data | SQLite `mirror.db` | all rows, DTO included |
| Art | Coil memory + disk | 20% of RAM, 256 MB disk |
| Trickplay sheets | files under `cacheDir/trickplay` | items played |
| MKV seek index | `cacheDir/seekidx` | one file per title |

- No HTTP response cache. No OkHttp `Cache`, no `Cache-Control` reuse, except for
  app-update checks.
- No in-memory list cache in the core: `homeSnapshot` runs the SQL again each call,
  because the query takes 8 ms.
- Images are not in SQLite. The old `image_lru` table was dropped (`schema.rs:148`).

## 5. Startup: UI first, slow work after the first frame

- `AppGraph.init` returns at once and builds the core on a background scope. Measured:
  first frame at 430 ms, `core.ready` at 1850 ms (same clock).
- `LaunchWarmup` runs the first Home snapshot during launch and hands it over with a
  `stale` flag instead of a blocking re-read (`app/.../data/LaunchWarmup.kt:71`).
- Deliberately after the first frame: the device-capability probe, the session
  validation call, and MediaSession construction (`MainActivity.kt:204`, `638`).
- Coil's disk-cache journal and the fonts are parsed off the main thread at launch
  (`JellybeamApp.kt:250`).
- The manifest removes `EmojiCompatInitializer`: its post-resume font fetch re-laid out
  every Home text node at the moment focus arrived.
- Hand-written Baseline Profile plus R8. Measured on a release build: first frame
  83 ms median, p90 frame 31.5 ms. JIT-cold install: 99 ms and 53.7 ms.

## 6. Navigation and focus: screens stay alive

- Every back-stack entry stays composed as a `RetainedScreenLayer`
  (`MainActivity.kt:728`). A pop reveals a live screen: no reload, no re-layout, scroll
  and focus intact.
- Focus is a subsystem of its own (`app/.../ui/focus/`): `FocusMemory`, `FocusSeat`,
  `FocusZone`, `LayerReentry`, `RefreshFocusGuard`, `RefreshRestoreOwner`. A returning
  screen restores the exact card, and the restore cannot race the default focus grab.
- A custom `BringIntoViewSpec` pins the focused card at a fixed point instead of the
  viewport edge, so the focus ring is never clipped and the row does not churn
  (`ui/cards/RowScroll.kt:15`).
- `derivedStateOf` in the hot screens.

## 7. Playback start

- The player is prewarmed 3 s after core ready, clear of Home's first paint
  (`PLAYER_PREWARM_DELAY_MS`).
- Settings are read concurrently with playback negotiation under one structured scope,
  which removed one IO-to-main hop. Measured `viewModel.start` to `exo.prepare`:
  89-93 ms before, 17-37 ms after (28 ms median).
- `ui.install` runs after `exo.prepare`; `mediaSession.ready` no earlier than
  `firstFrame`. Nothing slow sits in front of the first frame.
- Hold-to-seek glide and track preference run in Rust with no I/O per tick
  (`core/ffi/src/glide.rs`).

## 8. Images

- Own OkHttp client for art, 8 requests per host, 20 idle connections for 5 minutes, so
  art never waits on the player (`JellybeamApp.kt:368`).
- `RGB_565` bitmaps: 2 bytes per pixel instead of 4, so half the decode memory. Not a
  compression step. Costs alpha (art is opaque) and 16-bit color (banding in dark
  gradients).
- 150 ms crossfade only for network loads. A disk or memory hit draws at once.
- Image URL is built in Rust, under 1 ms per call.
- `maxWidth` is sent per card, so the server sends a small rendition.

## 9. Measurement

- `perf frames count=587 janky=3 p50Ms=8.3 p90Ms=15.1` every 10 s, from
  `Window.OnFrameMetricsAvailableListener`, computed on a background thread.
- FFI calls timed per call, images aggregated per 10 s, playback in phase marks.
- The layer is off unless `log.tag.JellybeamTV` is DEBUG, so the release build can be
  measured. Reasons and budgets live in `docs/10-perf-logging.md`.

## 10. Why the sum works

1. Every repeated cost is precomputed (the mirror) or moved off the critical path
   (startup, playback, art).
2. Drawing a list never waits on the network.
3. Returning to a screen rebuilds nothing.
4. Every step is measured, and the reason is written next to the code.

## 11. Honest translation to Pelagica

### Already done

| Jellybeam | Pelagica today |
|---|---|
| Art on its own connection pool | `HTTPCaching.imageSession`: own `URLSession`, own `URLCache`, 8 connections per host |
| Decode at the size drawn | `ImageLoader` decodes with ImageIO downsample at the card's pixel size |
| Request coalescing | `InFlight` merge in `ImageCache.swift` |
| Own image disk + memory cache | `URLCache` 200 MB + `ImageMemoryCache` |
| Drop unused app work | backlog cleanup in `39e6060` |
| Defer a session check | one `getCurrentUser` per sign-in (`AppState.ensureCurrentUser`) |

### Worth taking

| Item | Effort | Value | Note |
|---|---|---|---|
| Library mirror in SQLite | Large: new store, sync engine, deltas, prune | Highest: removes the requests behind Home and library rows | SQLite is available on tvOS. Our `ShelfCache` (JSON files) is the closest thing we have and would be replaced |
| Keep pushed pages alive on back | Medium: our `NavigationStack` rebuilds a page on push | High: instant back, scroll and focus kept | Needs a retained-layer scheme of our own |
| Defer non-critical work past first frame | Small | Medium | e.g. subtitle style load, settings warm |
| Frame counter | Small | Needed to judge the two items above | You said no, so this is not planned |

### Do not copy

| Item | Why |
|---|---|
| RGB_565 bitmaps | iOS decodes at 32 bits; forcing 5-6-5 needs a `CGBitmapContext` draw over every image, and it bands P3 gradients. Measure first |
| Baseline Profile, R8, dexopt | Android only |
| Hold-to-seek glide in Rust | We would write it in Swift; no gain from the language |
| Removing `EmojiCompatInitializer` | Android only |

## 12. Open questions before any work

1. How big is a full library mirror for your server, in rows and bytes?
2. Does the app need offline browsing, or only fast browsing on a live link?
3. What does Home cost today: how many requests, and how many bytes? No measurement
   exists yet.
4. Can we keep a page alive on back without breaking the tab bar and the player cover?

## 13. Sources

- `core/media-cache/src/{lib,schema,pool,writer,sync,query,watch_grace}.rs`
- `core/ffi/src/{object,glide,settings}.rs`, `core/ffi/src/home/{mod,classic}.rs`
- `app/src/main/kotlin/tv/jellybeam/{JellybeamApp,MainActivity}.kt`
- `app/src/main/kotlin/tv/jellybeam/data/{CoreGateway,LaunchWarmup}.kt`
- `app/src/main/kotlin/tv/jellybeam/ui/focus/*`, `ui/cards/RowScroll.kt`
- `docs/10-perf-logging.md`, `docs/15-focus-and-selection.md`
