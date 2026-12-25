//
//  PlaybackSession+Upscaling.swift
//  Pelagica
//

import AetherEngine
import Foundation
import Get
import JellyfinAPI

extension PlaybackSession {
    /// A series' genres do not change between its episodes. Keyed by series ID for this process.
    static var seriesIsAnimation: [String: Bool] = [:]

    /// The per-video upscale chip state. Nil hides the chip: the session never upscaled and the
    /// viewer did not turn it off.
    var upscaleToggleState: PlayerUpscaleOptions.ToggleState? {
        PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: controller.upscaleStatus != nil,
            stageDisabled: controller.upscaleStatus?.disabledReason != nil,
            override: upscalingOverride
        )
    }

    /// Picks the upscale values for this load. `lineArtUpscaling` only applies to animated titles;
    /// a Jellyfin episode carries no genres of its own, so its series' genres are read once.
    func upscaleOptionsForLoad(client: JellyfinClient?) async -> PlayerUpscaleOptions {
        let preferences = appState?.playbackPreferences
        let animated = await isAnimatedForLoad(preferences: preferences, client: client)
        let setting = PlayerUpscaleOptions.Settings(
            enhancedUpscaling: preferences?.enhancedUpscaling ?? true,
            lineArtUpscaling: preferences?.lineArtUpscaling ?? true,
            animationStyle: preferences?.animationStyle ?? .sharp,
            fullHDUpscaling: preferences?.fullHDUpscaling ?? false,
            deinterlaceDecomb: preferences?.deinterlaceDecomb ?? true,
            forceDolbyVisionOnNonDVDisplay: preferences?.forceDolbyVisionOnNonDVDisplay
                ?? PlaybackPreferences.defaultForceDolbyVision,
            preferHDR10PlusOverForcedDolbyVision: preferences?.preferHDR10PlusOverForcedDolbyVision
                ?? PlaybackPreferences.defaultPreferHDR10Plus
        )
        return PlayerUpscaleOptions.make(
            setting: setting,
            override: upscalingOverride,
            animated: animated
        )
    }

    /// Whether this title should use the line-art scaler. Only checked when upscaling and the
    /// line-art option are both on.
    func isAnimatedForLoad(
        preferences: PlaybackPreferences?,
        client: JellyfinClient?
    ) async -> Bool {
        let enhanced = preferences?.enhancedUpscaling ?? true
        let lineArt = preferences?.lineArtUpscaling ?? true
        guard PlayerUpscaleOptions.upscaleSwitch(enhanced, override: upscalingOverride), lineArt else {
            return false
        }
        var genres = currentItem.genres ?? []
        if genres.isEmpty, let seriesID = currentItem.seriesID {
            if let cached = Self.seriesIsAnimation[seriesID] { return cached }
            var fetched = false
            if let series = await appState?.mirror.item(id: seriesID) {
                genres = series.genres ?? []
                fetched = true
            } else if let client,
                      let userID,
                      let series = try? await client.send(
                          Paths.userItem(itemID: seriesID, userID: userID)
                      ).value {
                genres = series.genres ?? []
                fetched = true
            }
            if fetched {
                let animated = PlayerUpscaleOptions.isAnimation(genres: genres)
                Self.seriesIsAnimation[seriesID] = animated
                return animated
            }
        }
        return PlayerUpscaleOptions.isAnimation(genres: genres)
    }

    /// Turns upscaling off or back on for the video that is playing, without touching the
    /// settings. The engine rebuilds at the current position with the changed options.
    func toggleUpscaling() {
        guard let state = upscaleToggleState, upscaleToggleTask == nil, let engine = controller.engine else {
            return
        }
        let enable = state == .disabled
        let previous = upscalingOverride
        upscalingOverride = enable
        upscaleToggleGeneration += 1
        let generation = upscaleToggleGeneration
        upscaleToggleTask = Task { [weak self] in
            guard let self else { return }
            defer { if self.upscaleToggleGeneration == generation { self.upscaleToggleTask = nil } }
            do {
                let preferences = self.appState?.playbackPreferences
                let lowResolution = PlayerUpscaleOptions.upscaleSwitch(
                    preferences?.enhancedUpscaling ?? true,
                    override: self.upscalingOverride
                )
                let fullHD = PlayerUpscaleOptions.upscaleSwitch(
                    preferences?.fullHDUpscaling ?? false,
                    override: self.upscalingOverride
                )
                try await engine.reloadAtCurrentPosition { options in
                    options.upscalesLowResolutionVideo = lowResolution
                    options.upscalesFullHDVideo = fullHD
                }
            } catch is CancellationError {
            } catch {
                guard self.upscaleToggleGeneration == generation else { return }
                self.upscalingOverride = previous
            }
        }
    }

    /// Drops the per-video upscale choice on item switch and player close.
    func resetUpscalingOverride() {
        upscaleToggleTask?.cancel()
        upscaleToggleTask = nil
        upscaleToggleGeneration += 1
        upscalingOverride = nil
        controller.upscaleStatus = nil
    }
}
