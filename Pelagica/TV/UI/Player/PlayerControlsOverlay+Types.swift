//
//  PlayerControlsOverlay+Types.swift
//  Pelagica
//

import CoreGraphics
import Foundation
import SwiftUI

/// Nested value types and constants for the player controls overlay.
extension PlayerControlsOverlay {
    enum Field: Hashable {
        case scrubber
        case restart
        case audio
        case subtitles
        case upscaling
        case playbackInfo
        case skip
        case nextEpisode
        /// A row in the open track panel, keyed by stream index (`nil` for "Off").
        case trackOption(Int?)
        case secondaryHeader
        case secondaryBack
        case searchOnline
        case searchLanguage(Int)
        case searchResult(Int)
        case searchRetry
        case deleteCancel
        case deleteDelete
        case deleteDismiss
    }

    struct ActiveSkipSegment: Equatable {
        let kind: SkipSegmentKind
        let startSeconds: TimeInterval
        let endSeconds: TimeInterval
    }

    struct SkipSegmentRanges: Equatable {
        let intro: ClosedRange<TimeInterval>?
        let recap: ClosedRange<TimeInterval>?
        let commercials: [ClosedRange<TimeInterval>]
    }

    var skipSegmentRanges: SkipSegmentRanges {
        SkipSegmentRanges(intro: introRange, recap: recapRange, commercials: commercialRanges)
    }

    static let jumpSeconds: TimeInterval = 10
    static let autoHideDelay: Duration = .seconds(3)
    /// How long the scrub position rests before it's committed
    static let scrubCommitDelay: Duration = .seconds(0.8)
    static let holdTickInterval: Duration = .milliseconds(80)
    static let swipeMoveCommandGrace: Duration = .milliseconds(400)
    static let burstWindow: Duration = .seconds(1.2)

    static let controlScrimStops: [Gradient.Stop] = [
        .init(color: .clear, location: 0.00),
        .init(color: .black.opacity(0.45), location: 0.45),
        .init(color: .black.opacity(0.88), location: 1.00)
    ]
    static let titleScrimStops: [Gradient.Stop] = [
        .init(color: .black.opacity(0.75), location: 0.00),
        .init(color: .black.opacity(0.35), location: 0.55),
        .init(color: .clear, location: 1.00)
    ]
    static let controlScrimHeightFraction: CGFloat = 0.34
    static let titleScrimHeightFraction: CGFloat = 0.22

    struct ChipVisibility: Equatable {
        let restart: Bool
        let skip: Bool
        let nextEpisode: Bool
        let audio: Bool
        let subtitles: Bool
        let upscaling: Bool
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
        /// Trailing caption, such as "Hold to delete" on external subtitle rows.
        var hint: String?
        /// Pins this row as a fixed header above the scroll list (secondary subtitle door, back).
        var isPinnedHeader = false
        /// Pins this row as a fixed footer below the scroll list ("Search online...").
        var isPinnedFooter = false
        var separatorBelow = false
        var separatorAbove = false
        /// An external subtitle row that supports hold-to-delete.
        var isExternal = false

        init(
            kind: PlayerTrackOptionKind,
            title: String,
            hint: String? = nil,
            isPinnedHeader: Bool = false,
            isPinnedFooter: Bool = false,
            separatorBelow: Bool = false,
            separatorAbove: Bool = false,
            isExternal: Bool = false
        ) {
            self.kind = kind
            self.title = title
            self.hint = hint
            self.isPinnedHeader = isPinnedHeader
            self.isPinnedFooter = isPinnedFooter
            self.separatorBelow = separatorBelow
            self.separatorAbove = separatorAbove
            self.isExternal = isExternal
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
            case .searchOnline: -4
            }
        }
    }
}
