//
//  ScrubPreviewProvider.swift
//  Pelagica
//

import AetherEngine
import CoreGraphics
import Foundation
import Observation
import Synchronization

/// Session-scoped scrub-preview source. Publishes a ready-to-draw image for the position under
/// the knob, or asks the engine's compositor view for sources it colours. Nil image -> show time only.
@Observable
@MainActor
final class ScrubPreviewProvider {
    /// Frame to draw above the playhead; nil = show time only.
    private(set) var previewImage: CGImage?
    /// True while `previewView` holds the picture for the position under the knob. Dolby Vision
    /// Profile 5 / 10.0 only: the system compositor colours those, so they come as a view, not an image.
    private(set) var showsPreviewView = false
    /// The compositor-drawn preview, created on the first session that needs one.
    @ObservationIgnored private(set) var previewView: AetherScrubPreviewView?

    @ObservationIgnored private var enabled = false
    @ObservationIgnored private var extractor: FrameExtractor?
    /// Cache-backed VOD still source (engine segment cache, no second connection).
    /// Tried before `extractor`; nil when not resident so the extractor fallback runs.
    @ObservationIgnored private var cacheThumbnail: ((Double, Int) async -> CGImage?)?
    /// Frame-accurate resident still (seconds, maxWidth, isCancelled), asked once the knob has rested
    /// for `refineDelay` after a coarse keyframe was shown. nil result keeps the coarse picture.
    @ObservationIgnored private var refinedThumbnail: ((Double, Int, @escaping @Sendable () -> Bool) async -> CGImage?)?
    /// How long the knob has to rest before the coarse keyframe is replaced by the exact frame.
    @ObservationIgnored var refineDelay: Duration = .milliseconds(250)
    /// VOD server-trickplay source: seconds -> cropped tile image. Mutually exclusive
    /// with the extractor source; reset() clears it. The closure does its placement/URL work
    /// on the main actor, then hops off-actor to fetch.
    @ObservationIgnored private var serverThumbnail: ((Double) async -> CGImage?)?
    /// The session's sprites behind `serverThumbnail` when the player wired them; closed on reset().
    @ObservationIgnored private(set) var serverTiles: TrickplayTileStore?
    /// Compositor preview: shows `seconds` in the view and answers whether it did. Asked before the
    /// still sources, so a session it does not apply to has to answer false at once.
    @ObservationIgnored private var viewPreview: ((Double, AetherScrubPreviewView) async -> Bool)?
    /// Closes the engine's still decoders when a scrub ends. A 4K one holds 100 to 160 MB.
    @ObservationIgnored private var releaseDecoders: (() async -> Void)?

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    private let clock: any Clock<Duration>

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    /// Set up for a new session. `enabled` = Settings toggle (false = no-op);
    /// `extractor` nil if the source URL could not be built. `cacheThumbnail` is tried before the
    /// extractor: a resident segment decodes with no second connection.
    func configure(
        extractor: FrameExtractor?,
        cacheThumbnail: ((Double, Int) async -> CGImage?)? = nil,
        refinedThumbnail: ((Double, Int, @escaping @Sendable () -> Bool) async -> CGImage?)? = nil,
        viewPreview: ((Double, AetherScrubPreviewView) async -> Bool)? = nil,
        releaseDecoders: (() async -> Void)? = nil,
        enabled: Bool
    ) {
        reset()
        self.extractor = extractor
        self.cacheThumbnail = cacheThumbnail
        self.refinedThumbnail = refinedThumbnail
        self.viewPreview = viewPreview
        self.releaseDecoders = releaseDecoders
        self.enabled = enabled
    }

    /// Use a server trickplay closure as the VOD scrub source instead of the extractor.
    /// Mutually exclusive with configure(extractor:); reset() clears both.
    func configure(serverThumbnail: @escaping (Double) async -> CGImage?, enabled: Bool) {
        reset()
        self.serverThumbnail = serverThumbnail
        self.enabled = enabled
    }

    /// Server trickplay backed by the session's sprite store, which reset() closes.
    func configure(serverTiles: TrickplayTileStore, enabled: Bool) {
        configure(serverThumbnail: { seconds in await serverTiles.thumbnail(seconds: seconds) }, enabled: enabled)
        self.serverTiles = serverTiles
    }

    /// Open the decode context ahead of the first scrub frame to hide cold-start latency. Idempotent.
    func prewarm() {
        guard enabled, let extractor else { return }
        Task { await extractor.prewarm() }
    }

    /// Resolve one preview frame at `seconds`. Order: server trickplay (already instant), then
    /// cache-backed still (resident segment, no second connection), then the extractor.
    func resolveThumbnail(seconds: Double) async -> CGImage? {
        if let server = serverThumbnail { return await server(seconds) }
        if let cache = cacheThumbnail, let image = await cache(seconds, 320) { return image }
        if let extractor { return await extractor.thumbnail(at: seconds, maxWidth: 320) }
        return nil
    }

    /// The compositor view when the session draws its preview there, the still sources otherwise.
    /// Publishes only while `gen` is current.
    private func resolveAndPublish(seconds: Double, gen: Int) async {
        if let viewPreview {
            let view = previewView ?? AetherScrubPreviewView(frame: .zero)
            previewView = view
            if await viewPreview(seconds, view) {
                if gen == generation {
                    showsPreviewView = true
                    previewImage = nil
                }
                return
            }
        }
        let image = await resolveThumbnail(seconds: seconds)
        guard gen == generation else { return }
        previewImage = image
        showsPreviewView = false
        guard image != nil, serverThumbnail == nil else { return }
        await refine(seconds: seconds, gen: gen)
    }

    /// Replaces the coarse keyframe with the frame at `seconds` once the knob rests. The next
    /// `update` cancels the load task, which ends the wait or flags the decode in flight.
    private func refine(seconds: Double, gen: Int) async {
        guard let refinedThumbnail else { return }
        try? await clock.sleep(for: refineDelay)
        guard !Task.isCancelled, gen == generation else { return }
        let cancelled = CancelFlag()
        let image = await withTaskCancellationHandler {
            await refinedThumbnail(seconds, 320) { cancelled.isSet }
        } onCancel: {
            cancelled.set()
        }
        guard let image, gen == generation, !Task.isCancelled else { return }
        previewImage = image
    }

    /// Drive the preview to a scrub position (`fraction` 0...1). Debounced for local stills so a
    /// fast swipe does not decode per frame; `generation` drops stale results. Server trickplay is
    /// not debounced: a sprite in memory is a crop, and debouncing left a fast swipe blank until the
    /// finger rested.
    func update(fraction: Float, durationSeconds: Double) {
        guard enabled, durationSeconds > 0 else { return }
        let seconds = Double(max(0, min(1, fraction))) * durationSeconds
        guard serverThumbnail != nil || cacheThumbnail != nil || extractor != nil || viewPreview != nil else {
            return
        }

        generation += 1
        let gen = generation
        loadTask?.cancel()
        let debounce = serverThumbnail == nil
        let clock = self.clock
        loadTask = Task { [weak self] in
            if debounce {
                try? await clock.sleep(for: .milliseconds(60))
                if Task.isCancelled { return }
            }
            guard let self else { return }
            await self.resolveAndPublish(seconds: seconds, gen: gen)
        }
    }

    /// Cancel any pending scrub load (commit/cancel/idle-hide). Keeps `previewImage` so the next
    /// scrub opens on a picture; reset() drops it at session teardown.
    func clear() {
        loadTask?.cancel()
        loadTask = nil
        if let releaseDecoders { Task { await releaseDecoders() } }
    }

    /// Full session teardown. Drops the extractor reference; the session owns the extractor's
    /// `shutdown()`.
    func reset() {
        // Bump generation so a task suspended in the thumbnail await cannot publish a previous
        // session frame after reset.
        generation += 1
        loadTask?.cancel()
        loadTask = nil
        previewImage = nil
        showsPreviewView = false
        previewView?.clear()
        viewPreview = nil
        releaseDecoders = nil
        extractor = nil
        cacheThumbnail = nil
        refinedThumbnail = nil
        serverThumbnail = nil
        serverTiles?.close()
        serverTiles = nil
        enabled = false
    }
}

/// Polled by the engine's decode queue, set from the task's cancellation handler.
nonisolated private final class CancelFlag: Sendable {
    private let value = Atomic<Bool>(false)
    var isSet: Bool { value.load(ordering: .relaxed) }
    func set() { value.store(true, ordering: .relaxed) }
}
