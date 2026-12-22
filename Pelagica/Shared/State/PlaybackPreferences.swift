//
//  PlaybackPreferences.swift
//  Pelagica
//

import Foundation
import Observation

/// Device-level playback settings for scrub previews and server trickplay.
@Observable
@MainActor
final class PlaybackPreferences {
    private enum Keys {
        static let showScrubPreview = "playback.showScrubPreview"
        static let preferServerTrickplay = "playback.preferServerTrickplay"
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

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showScrubPreview = defaults.object(forKey: Keys.showScrubPreview) as? Bool ?? true
        self.preferServerTrickplay = defaults.object(forKey: Keys.preferServerTrickplay) as? Bool ?? true
    }
}
