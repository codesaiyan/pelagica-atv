//
//  PlayerControlsOverlay+Types.swift
//  Pelagica
//

/// Nested value types for the player controls overlay.
extension PlayerControlsOverlay {
    struct ChipVisibility: Equatable {
        let restart: Bool
        let skip: Bool
        let audio: Bool
        let subtitles: Bool
        let playbackInfo: Bool
    }

    enum TrackPanel {
        case audio
        case subtitles
        case secondarySubtitles

        var title: String {
            switch self {
            case .audio: Strings.Player.audiotracks
            case .subtitles: Strings.Common.subtitles
            case .secondarySubtitles: Strings.Player.secondaryTracks
            }
        }
    }

    struct TrackOption: Identifiable {
        let kind: PlayerTrackOptionKind
        let title: String

        init(kind: PlayerTrackOptionKind, title: String) {
            self.kind = kind
            self.title = title
        }

        init(streamIndex: Int?, title: String) {
            self.init(kind: .track(streamIndex), title: title)
        }

        var streamIndex: Int? {
            if case let .track(index) = kind { return index }
            return nil
        }

        var id: Int {
            switch kind {
            case let .track(index): index ?? -1
            case .secondaryHeader: -2
            case .back: -3
            }
        }
    }
}
