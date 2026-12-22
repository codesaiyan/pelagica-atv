//
//  PlaybackPreferences.swift
//  Pelagica
//

import Foundation
import Observation

/// Device-level playback settings for video processing, scrub previews and server trickplay.
@Observable
@MainActor
final class PlaybackPreferences {
    private enum Keys {
        static let showScrubPreview = "playback.showScrubPreview"
        static let preferServerTrickplay = "playback.preferServerTrickplay"
        static let enhancedUpscaling = "playback.enhancedUpscaling"
        static let lineArtUpscaling = "playback.lineArtUpscaling"
        static let animationStyle = "playback.animationStyle"
        static let fullHDUpscaling = "playback.fullHDUpscaling"
        static let deinterlaceDecomb = "playback.deinterlaceDecomb"
        static let forceDolbyVisionOnNonDVDisplay = "playback.forceDolbyVisionOnNonDVDisplay"
        static let preferHDR10PlusOverForcedDolbyVision = "playback.preferHDR10PlusOverForcedDolbyVision"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var showScrubPreview: Bool {
        didSet { defaults.set(showScrubPreview, forKey: Keys.showScrubPreview) }
    }

    /// ON = scrub preview pulls server trickplay tiles when the item has them (decode-free),
    /// else the on-device extractor. Default ON, with the on-device extractor as fallback.
    var preferServerTrickplay: Bool {
        didSet { defaults.set(preferServerTrickplay, forKey: Keys.preferServerTrickplay) }
    }

    /// Upscales SDR below 1080p on this device's GPU before it reaches the screen. The engine
    /// steps down or switches off where a device cannot keep up. Default ON.
    var enhancedUpscaling: Bool {
        didSet { defaults.set(enhancedUpscaling, forKey: Keys.enhancedUpscaling) }
    }

    /// Read only while `enhancedUpscaling` is on: animated titles get the engine's line-art
    /// scaler, which also takes 1080p and 10-bit SDR. Default ON.
    var lineArtUpscaling: Bool {
        didSet { defaults.set(lineArtUpscaling, forKey: Keys.lineArtUpscaling) }
    }

    /// The look of the line-art scaler for animated titles. Default Sharp.
    var animationStyle: AnimationUpscalingStyle {
        didSet { defaults.set(animationStyle.rawValue, forKey: Keys.animationStyle) }
    }

    /// 1080p SDR goes to the display through the engine's Lanczos scaler instead of the Apple
    /// TV's own bilinear one. Its own switch because it puts most of a library on the software
    /// player. Default ON.
    var fullHDUpscaling: Bool {
        didSet { defaults.set(fullHDUpscaling, forKey: Keys.fullHDUpscaling) }
    }

    /// Interlaced video runs through bwdecomb instead of bwdif. Default ON.
    var deinterlaceDecomb: Bool {
        didSet { defaults.set(deinterlaceDecomb, forKey: Keys.deinterlaceDecomb) }
    }

    /// On a display that reports no Dolby Vision, serve a Profile 8.1 source as Profile 5 so
    /// AVPlayer applies the RPU itself. Default OFF.
    var forceDolbyVisionOnNonDVDisplay: Bool {
        didSet { defaults.set(forceDolbyVisionOnNonDVDisplay, forKey: Keys.forceDolbyVisionOnNonDVDisplay) }
    }

    /// A source that carries HDR10+ skips the forced Dolby Vision route and keeps its HDR10+.
    /// Default OFF.
    var preferHDR10PlusOverForcedDolbyVision: Bool {
        didSet {
            defaults.set(
                preferHDR10PlusOverForcedDolbyVision,
                forKey: Keys.preferHDR10PlusOverForcedDolbyVision
            )
        }
    }

    static let defaultForceDolbyVision = false
    static let defaultPreferHDR10Plus = false

    /// The settings picker's view of the two upscaling switches.
    var upscalingMode: EnhancedUpscalingMode {
        get { EnhancedUpscalingMode(enhanced: enhancedUpscaling, lineArt: lineArtUpscaling) }
        set {
            enhancedUpscaling = newValue != .off
            lineArtUpscaling = newValue == .withAnimation
        }
    }

    /// The settings picker's view of the two Dolby Vision route values.
    var dolbyVisionOnHDR10Mode: DolbyVisionOnHDR10Mode {
        get {
            DolbyVisionOnHDR10Mode(
                force: forceDolbyVisionOnNonDVDisplay,
                preferHDR10Plus: preferHDR10PlusOverForcedDolbyVision
            )
        }
        set {
            forceDolbyVisionOnNonDVDisplay = newValue != .off
            preferHDR10PlusOverForcedDolbyVision = newValue == .hdr10PlusFirst
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showScrubPreview = defaults.object(forKey: Keys.showScrubPreview) as? Bool ?? true
        self.preferServerTrickplay = defaults.object(forKey: Keys.preferServerTrickplay) as? Bool ?? true
        self.enhancedUpscaling = defaults.object(forKey: Keys.enhancedUpscaling) as? Bool ?? true
        self.lineArtUpscaling = defaults.object(forKey: Keys.lineArtUpscaling) as? Bool ?? true
        self.animationStyle = defaults.string(forKey: Keys.animationStyle)
            .flatMap(AnimationUpscalingStyle.init(rawValue:)) ?? .sharp
        self.fullHDUpscaling = defaults.object(forKey: Keys.fullHDUpscaling) as? Bool ?? true
        self.deinterlaceDecomb = defaults.object(forKey: Keys.deinterlaceDecomb) as? Bool ?? true
        self.forceDolbyVisionOnNonDVDisplay = defaults.object(forKey: Keys.forceDolbyVisionOnNonDVDisplay) as? Bool
            ?? Self.defaultForceDolbyVision
        self.preferHDR10PlusOverForcedDolbyVision =
            defaults.object(forKey: Keys.preferHDR10PlusOverForcedDolbyVision) as? Bool
            ?? Self.defaultPreferHDR10Plus
    }
}
