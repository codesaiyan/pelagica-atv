# Player and Playback Reuse Assessment

Date: 2026-12-21
Scope: Pelagica player and playback code compared with a sibling tvOS player that also uses AetherEngine

## Summary

We can reuse parts of the sibling player. We cannot copy the whole player as a replacement.

The main reason is architecture. Pelagica uses a small SwiftUI player with native focus. The sibling player is a large multi-backend player that uses a UIKit `AVPlayerViewController` host and owns all remote input.

## Findings

- Both apps use the same AetherEngine commit: `da31ca6` (`7.84.0`). Engine APIs match.
- Both repositories use GPL-3.0. Adapted code stays under GPL-3.0.
- Pelagica player size: about 3,500 lines.
  - SwiftUI controls with native focus
  - `BaseItemDto` and `MediaStream` from `JellyfinAPI`
  - `@Observable` state
- Sibling player size: about 25,500 lines.
  - Multi-backend `MediaPlaybackBackend`
  - Its own `MediaItem` and `MediaTrack` types
  - UIKit `AVPlayerViewController` host that handles all remote presses and gestures
  - Live TV, Multiview, downloads, Picture in Picture
  - `SwiftAssRenderer` for styled ASS subtitles
  - A 5,000-line player view model
- The sibling `PlayerViewModel` and `PlayerHostController` are not drop-in code. They depend on sibling backend types, settings, and a UIKit host.
- The sibling player enables these AetherEngine package traits:
  - `TrueHDObjectAudio`
  - `DTSXObjectAudio`
  - `DolbyVisionStillReshaping`
  - `DolbyVisionFelCurves`
  Pelagica does not enable them. The sibling project writes traits with a custom project script because XcodeGen ignores that key.
- The sibling player uses `SwiftAssRenderer`. Pelagica does not allow that dependency today.

## Reusable code

Good candidates with low coupling:

- `NextEpisodePolicy`: countdown window, mid-file credits guard, next-episode warm timing.
- `SkipSegmentResolver`: recap, intro, and commercial skip rules.
- `SeekScan` and `SeekReadout`: hold-to-scan seeking ladder.
- `SiriRemoteJog` and `SiriRemoteEdgeClick`: touchpad ring and edge-click rules.
- `SubtitleMenuLayout`.
- `TrackSelectionMatcher` and `TrackDisplayFormatter`.
- `PlaybackCompletionReport` and completion-aware stop position.
- `PlaybackStreamSelection`: prewarm of the next stream.
- Pure engine helpers like `PictureAreaCache` and scrub preview logic.

Code that needs adaptation:

- Engine features: audio shaping, audio delay, upscaling, picture-area zoom, stats overlay.
- UI pieces: next-episode card, skip readout, stats panel. Keep Pelagica's SwiftUI focus model.

Code to avoid:

- Replacing Pelagica's player with the sibling `PlayerHostController`.
- Copying the sibling `PlayerViewModel` directly.
- Adding `SwiftAssRenderer` without approval.
- Enabling AetherEngine traits unless a chosen feature needs them.

## Suggested implementation plan

1. Choose one feature slice first.
2. Best first slice: next-episode countdown, completion reporting, and skip resolver. These are pure logic and easy to test.
3. Port pure logic into `Pelagica/Shared/Player`. Map it to `BaseItemDto` and `MediaStream`.
4. Wire it into `PlayerEngineController`, `PlaybackSession`, and the SwiftUI controls.
5. Add engine traits only for features that need them. Update `tools/generate-project.sh` if traits are added.
6. Build, add Swift Testing coverage, and check on the tvOS simulator.

## Video upscaling

### How the sibling player does it

The sibling player does not scale video itself. It gives AetherEngine options in `LoadOptions`:

- `upscalesLowResolutionVideo`
- `upscaleScaler` (`.automatic` or `.lineArt`)
- `upscalesFullHDVideo`
- `ewaLanczos`

Lanczos is not AI scaling. It is a traditional resampling filter. AetherEngine has several paths:

- SD SDR video (up to 1024x576) uses VideoToolbox low-latency super resolution on the Neural Engine, then Lanczos-3 to the display size.
- 720p SDR video uses Lanczos-3, or EWA Lanczos where the scale ratio repeats, for example 720p to 4K.
- The `.lineArt` scaler uses neural networks made for animation. It also accepts 1080p and 10-bit SDR.
- Full HD upscaling runs Lanczos-3 (or EWA Lanczos where it fits) on SDR 1080p video.

The sibling settings are:

- Enhanced Upscaling: on by default, with an option to add line-art scaling for animated titles.
- Line-art titles are found by genre, including translated names such as Anime and Animation.
- Full HD upscaling: off by default, because it moves most of a library to the software player.
- EWA Lanczos is enabled for every Lanczos plan. The engine uses it only where the ratio repeats.
- A per-video player button turns upscaling off or on by calling `reloadAtCurrentPosition` with the new options.
- The player watches `engine.$activeUpscale` and shows the active stage in Stats for Nerds.

### Limits from AetherEngine

- The upscale stage runs only on a real device. The simulator does not build it and refuses the route.
- It needs tvOS 26 or later and a display larger than the source.
- Normal upscaling runs only on SDR, non-Dolby-Vision video with the right bit depth and pixel format.
- It does not run on a wireless AirPlay route or a live session with demuxed audio.
- A taken route uses the software player. This can lose AVPlayer-only features such as native Picture in Picture, and E-AC-3 Atmos objects play as their channel bed.
- When the stage misses its frame budget, it drops a stage or turns itself off for the session.

### Can Pelagica use it?

Yes. Pelagica pins the same AetherEngine commit, so these `LoadOptions` fields and `engine.$activeUpscale` exist today.

Pelagica does not use them yet:

- `PlayerEngineController.load` leaves all upscale options at their defaults (off).
- There is no playback settings store for device values.
- `SettingsContent` has no video or playback section.
- `PlaybackInfoPanel` does not show the upscale stage.

The four AetherEngine traits used by the sibling player are for object audio and Dolby Vision. Upscaling does not need a new package trait. It needs no new dependency.

### Implementation plan for Pelagica

1. Add a small device-level playback settings store for `enhancedUpscaling`, `lineArtUpscaling`, and `fullHDUpscaling`, backed by `UserDefaults`.
2. Add the settings rows to `SettingsContent` and text tokens to `Strings`.
3. Pass the upscale options into `PlayerEngineController.load`: `upscalesLowResolutionVideo`, `upscaleScaler`, `upscalesFullHDVideo`, and `ewaLanczos`.
4. Add a pure helper that picks `.lineArt` for animation genres, with series genre lookup for episodes, and add Swift Testing coverage.
5. Subscribe to `engine.$activeUpscale` in `PlayerEngineController.observeEngine()` and show the stage in `PlaybackInfoPanel`.
6. Optionally add a player toggle that calls `engine.reloadAtCurrentPosition` with changed options.
7. Use `Task.sleep(for:)`, `@Observable`, and existing spacing and typography tokens. Do not add a new image or video library.
8. Build and test on the simulator for the off path. Test the real stage on an Apple TV.

## Player skin port

Goal: give Pelagica the Sodalite tvOS player skin (chrome over the video) with SwiftUI and native focus, while keeping Pelagica's `PlaybackSession`, `PlayerEngineController`, and AetherEngine playback path.

### What the Sodalite skin is

- Two scrims: a bottom gradient (clear, 0.45 black at mid, 0.88 black at the bottom, 34% of screen height) and a top gradient (0.75 black down to clear, 22% of screen height).
- Two-line title at top left: header in semibold, subtitle under it at 70% white. Device clock at top right.
- Transport at the bottom:
  - a trailing row of chips: skip prompt, audio, subtitles, playback info. A chip shows its glyph only. Focused, it fills with the accent and reveals a "Subject: value" label; a chip away from its default state keeps a white glyph.
  - a thin timeline that thickens when active, with a played fill, seek trail, and round knob.
  - elapsed time at the left, `-remaining` at the right, a paused glyph at the leading edge, and a seek readout that follows the knob. A press shows its interval and adds up a burst; a hold shows its rate.
  - a scrub card with a trickplay frame and clock under it, or a large clock when no frame is available.
- Floating glass skip pill in the bottom-right corner while the transport is hidden.
- Track menu: 560 pt material panel, 12 pt radius, 56 pt rows, highlighted row at 25% white, checkmark on the active row.
- Playback info panel: right-anchored 560 pt material panel, 18 pt radius, accent section titles, 180 pt label column.

### How Pelagica maps it

Pelagica uses SwiftUI focus instead of the Sodalite UIKit host cursor. Sodalite's `controlsFocus` enum, host press machine, and on-screen cursor are replaced by native `@FocusState` on the scrubber and chip buttons.

| Sodalite | Pelagica |
| --- | --- |
| `PlayerOverlayView` | `TV/UI/Player/PlayerControlsOverlay.swift` (scrims in `PlayerControlScrims`, top bar in `PlayerControlsTopBar`, buffering in `PlayerBufferingIndicator`) |
| `TransportBar` | `TV/UI/Player/PlayerControlsTransportBarView.swift` (chips, scrubber button, move commands) |
| timeline, time row, preview | `ScrubberBar.swift`, `PlayerProgressBarView.swift`, `PlayerTimeRowView.swift`, `PlayerScrubPreviewArea.swift`, `SeekTrail.swift` |
| `SeekReadoutView`, `SkipGlyph` | `TV/UI/Player/SeekReadoutView.swift`, `Shared/Player/SeekReadout.swift`, `Shared/Player/SkipGlyph.swift`, `PlayerTransportReadout.swift` |
| `TransportTrackLabel` | `PlayerTransportChipView.swift`, `PlayerChipFace.swift` |
| `PlayerTrackDropdownList` | `PlayerTrackPanelView.swift`, `TrackOptionButtonStyle.swift` |
| `StatsOverlayView` | restyled `PlaybackInfoPanel.swift` |
| `PlayerGlassPill`/skip pill | `PlayerGlassPill.swift`, `PlayerSkipHintView.swift` |
| `PlayerClockText` | `PlayerClockText.swift` |
| title overlay | `PlayerControlsHeaderView.swift` |

Adaptations:

- Pelagica's accent is white, not Sodalite's orange, so the focused chip, playhead, and knob are white with black chip text.
- Pelagica has no live TV, PiP, speed, chapters, episode picker, upscaling, or picture mode in the player. Those stay out of scope or are deferred.
- Buffered-ahead segment in the timeline is implemented. Online subtitle search and hold-to-delete are still deferred.
- The skip action is a chip while the transport is visible and a focusable floating pill while hidden, so Select still triggers it.
- Menu/Back handling stays with Pelagica's existing `onExitCommand` flow.
- Pure logic (`SkipGlyph`, `SeekReadout`, `PlayerChipFace`, `PlayerTransportReadout`) is written as value types and pure functions.

### UIKit question

No new UIKit is needed for the skin. Every new view is SwiftUI.

The existing UIKit exceptions stay because SwiftUI has no replacement for them:

- `DirectionalHoldDetector.swift`: remote arrow hold detection.
- `TouchpadPanView.swift` and `TouchpadScrubDetector.swift`: indirect-touch pan scrubbing on the Siri Remote.
- `NowPlayingPublisher.swift`: Now Playing info, artwork, and idle timer.
- `TabBarBackPressHandler.swift`: Menu press interception.

Sodalite's player UI used UIKit for reasons that do not apply to Pelagica:

- `PlayerHostController` and `AVPlayerViewController` host: Pelagica uses `AetherPlayerSurface` and native SwiftUI focus.
- `ControlScrimLayer` (`CABasicAnimation` scrim fade): replaced with SwiftUI opacity animation. Trade-off: under Match Frame Rate at 23.976 Hz the gradient fade can step slightly. If device testing shows it is visible, this is the one place to revisit.
- `ScrubPreviewViewHost`: Sodalite's compositor preview for Dolby Vision P5/10.0. Pelagica uses trickplay thumbnails.
- `SeekReadoutMetrics` (`UIImage` symbol height): replaced with typography tokens.
- `DisplayRefreshMonitor` and scene-size lookups: not needed outside the AVKit host.

### Remaining gaps

- Picture mode picker chip.
- Next-episode chip, prompt, and countdown ring in the transport (Pelagica auto-advances at the end). The pure `NextEpisodePolicy` helper is implemented; the UI is not.
- Optional device polish (focus movement order between chips and timeline).
- Full side-by-side review of slices 1-6 against `~/code/Sodalite` (started, not finished).

Online subtitle search and hold-to-delete are implemented in slice 6. The SwiftUI long-press gesture on external subtitle rows has not been checked on a device or with remote interaction; if it conflicts with Select, stop and ask before adding UIKit.

See "Deferred port plan" below for the implementation plan for these gaps.

## Deferred port plan

Status: in progress. Last update: 2026-12-21.

### Progress

Completed and committed:

- Slice 1: pure helpers and tests: `PlaybackEndEstimate`, `PlaybackBufferPolicy`, `NextEpisodePolicy`/`NextEpisodeCountdown`, `PlayerTitleLines` (`3f5f425`).
- Slice 2: end time, buffered timeline segment, movie year on the title line (`28ad0e4`).
- Slice 3: hold scan rate ladder, latch, readout, and seek trail opacity (`0f40e7d`).
- Slice 4: restart chip and focus order (`9356285`).
- Sodalite alignment for slices 1-4 rules and scan timing (`3353c9c`).
- Slice 5: secondary subtitles: candidates, conflict handling, sidecar selection, cue overlay, pinned menu header and submenu (`a3f4b03`).
- Slice 6: online subtitle search (`Search online...`), language rows, result sort, download polling and timeout retry, delete prompt, external-row hint, hold-to-delete, stream refresh and signature remap (`428092f`).
- Slice 7: picture mode picker chip. Skipped by request.
- Slice 8: next-episode successor resolution from the queue or adjacent episode, warm PlaybackInfo moved to time ticks, prompt trigger window and credits filter, countdown anchor and ring, transport chip between Skip and Audio, floating glass pill with metadata line, Menu/Back cancel, scrub-back reset, and one shared advance function. No commit yet.

Checks: focused Swift Testing suites pass (59 tests in `NextEpisodePolicyTests`, `NextEpisodePromptTests`, `PlaybackQueuePolicyTests`, `PlayerChipFocusOrderTests`, `PlayerControlsTests`, `SecondarySubtitleTests`, `PlaybackSessionTests`); SwiftLint has 0 violations on changed files. The UI has not been viewed in the simulator. Hold-to-delete uses a SwiftUI long press and was not tested with remote input. The next-episode chip, floating pill, ring and focus handover were not tested with remote input.

Remaining work:

1. Optional device polish: focus movement order between chips and timeline.
2. Device check of the slice 6 hold-to-delete gesture and the slice 8 prompt/countdown focus flow.

The detailed plan below is kept for reference.

Visual rule: the player UI must look exactly like Sodalite. Match Sodalite's layout, spacing, sizes, materials, colors, icons, labels, focus look, animations, and states. Do not invent a new look. The only exception is Pelagica's accent color, which stays white with black text on focused chips, as recorded below.

Scope: the gaps listed above. Out of scope and not wanted: quality picker. Also out of scope: speed, upscaling, Picture in Picture, chapter and episode pickers, live TV, and the extra Stats for Nerds rows.

Defaults while Pelagica has no playback settings screen:

- Next episode: countdown on, 10 seconds, prompt on, autoplay on.
- Picture mode: `Original` at the start of each item. In-player pick lasts for that session.
- Subtitle search and delete: available when the Jellyfin server supports them.
- Hold-to-delete: try SwiftUI long press first. If it conflicts with Select on tvOS, stop and ask before adding UIKit.

### 1. Timeline and time row

#### End time

- Add one pure helper for the estimated end date from remaining seconds and rate. Pelagica is always 1x today.
- Track `remainingSeconds` and its sample date in `PlaybackClock`.
- Paused estimate starts at `Date()` so the end moves with the wall clock. Scrubbing estimate uses the scrub target.
- Add `PlayerEndTimeText` beside the remaining time. Format as `Ends at 0:36` with locale-aware `FormatStyle`.
- Hide it when duration is unknown, and hide it when the seek readout covers it.
- Files: new `PlaybackEndEstimate.swift`, new `PlayerEndTimeText.swift`, `PlaybackClock.swift`, `PlayerTimeRowView.swift`, `PlayerControlsTransportBarView.swift`, `Strings.swift`.
- Tests: playing, paused, scrubbing, unknown duration, zero rate.

#### Buffered-ahead segment

- Observe `engine.clock.$bufferedPosition`. Add `bufferedSeconds` to `PlaybackClock` and subscribe in `PlayerEngineController.observeEngine()`.
- Add one pure clamp: `bufferedPosition / duration` limited to 0...1, zero when duration is zero.
- Draw a white 40% capsule above the unplayed track and below the played part. Draw nothing when the buffered point is at or behind the knob.
- Files: `PlaybackClock.swift`, `PlayerEngineController+Playback.swift`, `PlayerProgressBarView.swift`, new pure helper.
- Tests: clamp, zero duration, buffered behind playhead.

#### Hold scan rate and seek trail

- Port Sodalite's pure `SeekScan` state machine and rate ladder: `8, 32, 128, 256`. The `256x` stage only applies to titles of 90 minutes or more.
- Hold starts a preview scan. The stage climbs every 1.5 seconds. Ticks move by elapsed time, not tick count, at about 80 ms.
- Release latches the scan at its current stage. Press the same way to step up. Press the other way to step down, or reverse at the bottom stage.
- Select or Play commits the seek. Menu cancels it. A touchpad swipe takes over and cancels the scan.
- Remove the current fixed-step hold loop and its 0.8-second auto-commit for scans.
- The readout becomes `.hold(rate:direction:)`, so it shows `8x`, `32x`, `128x`, or `256x` instead of `goforward.30`.
- `SeekTrail` uses Sodalite's `holdStageFraction`: press 0.3 opacity, hold 0.15 + 0.35 × stage fraction.
- Keep the current discrete-press readout for taps.
- Files: `SeekReadout.swift`, new `SeekScan.swift`, `PlayerTransportReadout.swift`, `PlayerControlsOverlay.swift`, `PlayerControlsOverlay+Actions.swift`, `PlayerControlsTransportBarView.swift`, `SeekTrail.swift`.
- Tests: ladder for short and long titles, stage climb, latch, press up/down/reverse, trail fractions, readout text.

### 2. Transport chips and menus

#### Restart chip

- Add a `Restart` chip with `arrow.counterclockwise` and a `PlayerChipFace.restart` value.
- Action: cancel any scan or pending scrub, seek to 0, play, and report position 0 at once so the server moves the resume point to the start.
- Show it when playback has started and position is past the start.
- Add `.restart` to focus fields and place it first, matching Sodalite order.
- Files: `PlayerChipFace.swift`, `PlayerControlsOverlay.swift`, `PlayerControlsOverlay+Actions.swift`, `PlayerControlsTransportBarView.swift`, `PlaybackSession.swift` or reporting extension, `Strings.swift`.
- Tests: show rule, focus order fallback when Restart is absent.

#### Next Episode chip and countdown ring

- Resolve the next item once per session after the first frame. Use the queue when present, otherwise `fetchNextEpisode()`.
- Reuse the existing warmed `PlaybackInfo`. Move the warm check from progress reports to time ticks so it is not limited to the 10-second report cadence.
- Port pure `NextEpisodePolicy`:
  - Prompt opens at a valid outro marker, or at 30 seconds left when there is no marker.
  - Ignore an outro marker that sits too far from the end to be credits.
  - Countdown is 10 seconds. Without an outro marker it waits until the last 10 seconds, so no ring is shown at first.
  - Cap countdown at real remaining time.
- Add `NextEpisodeCountdown.ringTarget(remaining:total:)`. Draw a depleting white arc around `play.fill`.
- Visible controls: `Next Episode` chip between Skip and Audio. Hidden controls: glass pill at bottom-right, matching the skip pill, with metadata above it (`S1, E3 · Title`).
- Select on the prompt switches now. Countdown zero switches automatically.
- Menu/Back cancels this pass. Scrubbing back out of the window resets the latch.
- At real end of media, keep auto-advance when the prompt was dismissed. Use one shared advance function so end-of-playback and countdown cannot both advance.
- Files: new `NextEpisodePolicy.swift`, new `NextEpisodeCountdown.swift`, new `NextEpisodePromptView.swift` or chip/pill views, `PlaybackSession.swift`, reporting and queue helpers, `PlayerControlsOverlay.swift`, transport bar, `Strings.swift`.
- Tests: trigger window, credits-marker filter, countdown start for both anchors, ring target, end-of-playback routing, queue next.

#### Secondary subtitle

- Add a second subtitle state: selected stream, candidates, cues, max cue span, loading state.
- Candidates: text tracks only, never bitmap tracks, never the current primary track.
- AetherEngine support exists: `selectSecondarySubtitleTrack(index:)`, `clearSecondarySubtitle()`, `$secondarySubtitleCues`, and secondary sidecar selection.
- Use the same sidecar URL path as the primary track. A secondary track never burns in.
- Menu: pinned header `Secondary: Off` or `Secondary: English`, then a submenu with `Back`, `Off`, and candidate tracks.
- Draw secondary cues with the same subtitle style, above the primary cue, so both stay readable.
- When the primary changes or tracks renumber, remap both selections by stream signature. Clear a secondary that becomes the primary.
- Tests: candidate filter, signature remap, primary/secondary conflict, cue selection.

#### Online subtitle search (`Search online...`)

- JellyfinSDK has the requests: `Paths.searchRemoteSubtitles`, `Paths.downloadRemoteSubtitles`, `Paths.deleteSubtitle`.
- Add session methods and `SubtitleSearchService`.
- The server needs a subtitle provider installed, such as OpenSubtitles. Without one, show the search error message.
- Add a subtitle search overlay:
  - Language row.
  - Loading, empty, error, results, and downloading states.
  - Result rows with name, provider, download count, exact-match mark.
  - Exact matches first, then most downloaded.
  - On download, poll `PlaybackInfo` for the newly attached external stream, then select it.
  - Timeout state with `Try again`. Do not re-issue the download.
- Show the Subtitles chip when search is available, even with zero tracks. Otherwise `Search online...` cannot be reached.
- Pure helpers: result sorting, external stream signatures, new stream lookup, index remap.
- Tests with a `URLProtocol` mock, like `ItemActionsTests`.

#### Hold to delete external subtitle

- External subtitle rows show the trailing hint `Hold to delete`. Embedded rows do not.
- Hold Select on an external row: open a confirmation prompt with `Delete` and `Cancel`. Focus starts on `Cancel`.
- Delete: clear primary or secondary selection if that row is active, call `Paths.deleteSubtitle`, refresh streams, remap remaining tracks, and remove the engine sidecar.
- Error: show `Could not delete the subtitle. You may not have permission.`
- Try SwiftUI `onLongPressGesture` on the focused row. If it conflicts with Select on tvOS, stop and ask before adding a UIKit wrapper.
- Files: `PlayerControlsOverlay+Actions.swift`, track panel rows, new delete prompt view, new `SubtitleTrackSignature.swift` or similar, session extension, `Strings.swift`.
- Tests: signature remap, removal, active selection clearing, focus behavior not covered by unit tests.

#### Picture mode chip

- Port pure `FillRatio` and `PictureChoice`:
  - `Original`
  - `Fit`, and `Fit (ratio)` when detection finds bars
  - `Fill (Auto)`, `Fill (4:3)`, `Fill (1.85:1)`, `Fill (2:1)`, `Fill (2.39:1)`
  - `Fit` and `Fill (Auto)` follow detected picture area. Manual ratios override it.
- AetherEngine support exists: `setFillPictureArea(_:scaling:animated:)`, `PictureAreaScanner`, and `makeFrameExtractor()` for the loaded session.
- Add session picture state. Default `Original` on each new item. Keep the pick across same-item reloads such as subtitle changes.
- Start a scan after the first frame with a dedicated extractor. Run a first pass, then check again every 10 seconds while the choice follows detection. Cache the area in memory per server/item/media source.
- Apply: `Original` clears the area; `Fit` uses the model area with `.fit`; `Fill` uses `.cover`.
- If scanning cannot run, disable `Fit` and `Fill (Auto)` only. Manual ratios still work.
- Chip label `Picture: Original`, `Picture: Fit`, or `Picture: Fill`; glyph changes by mode. Menu rows show checkmark and disabled state.
- Clear scan and state on item switch and player close.
- Files: new `FillRatio.swift`, `PictureChoice.swift`, `PictureAreaState.swift` and cache, session extension, chip/menu updates, `Strings.swift`.
- Tests: area geometry, titles, enabled rules, scan-state transitions. Use a fake still source for scanner tests if the API allows it.

#### Focus order

- Final visible order: Restart, Skip segment, Next Episode, Audio, Subtitles, Picture, Playback Info.
- Add new focus fields. Update panel close focus, fallback focus, initial row logic, and left/right movement.
- No new UIKit.
- Keep visible text in `Strings`/`DetailStrings`, and use existing typography and spacing tokens.

### 3. Title overlay

- Add one pure title-lines type shared by the player title and Now Playing metadata.
- Header: series name for episodes; item name otherwise.
- Subtitle: episode line for episodes; production year string for movies; `nil` when a movie has no year.
- Files: new `PlayerTitleLines.swift`, `PlaybackSession.swift`, `PlaybackSession+Resolution.swift` where metadata is set, `PlayerControlsTopBar.swift` call site.
- Tests: episode, movie with year, movie without year.

### Implementation order

1. Pure helpers and tests: end estimate, buffer clamp, seek scan and ladder, next-episode policy, picture choice, title lines.
2. Timeline and title year.
3. Restart chip and focus order.
4. Secondary subtitles, search, delete.
5. Picture mode.
6. Next Episode prompt and countdown.

After changes: regenerate the project, build, run focused unit tests, lint, install, and launch on the simulator. Do not claim visual or focus checks that were not viewed.

## Status

Player skin port implemented in SwiftUI. Deferred port slices 1-6 are committed. Slice 7 (picture mode picker chip) was skipped by request. Slice 8 (next episode chip, prompt and countdown ring) is implemented and uncommitted. See "Progress" above for checks and remaining work.
