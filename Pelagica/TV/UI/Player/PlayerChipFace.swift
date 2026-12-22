//
//  PlayerChipFace.swift
//  Pelagica
//

import Foundation

/// What one transport chip says and shows.
/// The label reads "Subject: value". A chip that is away from its usual state sets `isNoted`.
nonisolated struct PlayerChipFace: Equatable, Sendable {
    let label: String
    let icon: String
    var isNoted = false

    static func audio(trackName: String?) -> PlayerChipFace {
        PlayerChipFace(
            label: trackName.map { Strings.Player.chipAudio($0) } ?? Strings.Item.audio,
            icon: "speaker.wave.2"
        )
    }

    static func subtitles(trackName: String?) -> PlayerChipFace {
        PlayerChipFace(
            label: trackName.map { Strings.Player.chipSubtitles($0) } ?? Strings.Player.chipSubtitlesOff,
            icon: "captions.bubble",
            isNoted: trackName != nil
        )
    }

    /// Filled while the stage runs, outline once the viewer turned it off.
    static func upscaling(_ state: PlayerUpscaleOptions.ToggleState?) -> PlayerChipFace {
        if state == .disabled {
            return PlayerChipFace(label: Strings.Player.upscalingOff, icon: "wand.and.sparkles")
        }
        return PlayerChipFace(
            label: Strings.Player.upscalingOn,
            icon: "wand.and.sparkles.inverse",
            isNoted: state == .enabled
        )
    }

    static func playbackInfo(isOpen: Bool) -> PlayerChipFace {
        PlayerChipFace(
            label: Strings.Player.playbackinfo,
            icon: "info.circle",
            isNoted: isOpen
        )
    }

    static let restart = PlayerChipFace(label: Strings.Player.restart, icon: "arrow.counterclockwise")

    static let skipSegmentIcon = "forward.end.fill"
    static let nextEpisodeIcon = "play.fill"
}
