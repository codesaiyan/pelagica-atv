//
//  SkipSegmentKind.swift
//  Pelagica
//

import Foundation

/// The kinds the player offers a one-press skip for. Outro is covered by the next-episode
/// prompt rather than a skip pill.
enum SkipSegmentKind: Equatable, Sendable {
    case recap
    case intro
    case commercial

    var title: String {
        switch self {
        case .recap: return Strings.Player.skiprecap
        case .intro: return Strings.Player.skipintro
        case .commercial: return Strings.Player.skipcommercial
        }
    }
}

/// Pure rules for which segment is skippable at the current position.
enum SkipSegmentResolver {
    /// Stops the pill popping before the titles start when a marker begins at zero.
    static let visibleFloorSeconds: TimeInterval = 0.5
    /// Hides the pill shortly before the segment ends so it does not outlive what it skips.
    static let hideBeforeEndSeconds: TimeInterval = 1

    /// Recap wins over an intro that runs straight after it. Commercials come last, sorted by
    /// start, so back-to-back breaks chain through the same pill.
    static func active(
        recap: ClosedRange<TimeInterval>?,
        intro: ClosedRange<TimeInterval>?,
        commercials: [ClosedRange<TimeInterval>],
        time: TimeInterval
    ) -> PlayerControlsOverlay.ActiveSkipSegment? {
        func segment(
            _ kind: SkipSegmentKind,
            _ range: ClosedRange<TimeInterval>
        ) -> PlayerControlsOverlay.ActiveSkipSegment {
            PlayerControlsOverlay.ActiveSkipSegment(
                kind: kind,
                startSeconds: range.lowerBound,
                endSeconds: range.upperBound
            )
        }
        let candidates = [
            recap.map { segment(.recap, $0) },
            intro.map { segment(.intro, $0) }
        ].compactMap { $0 }
            + commercials.map { segment(.commercial, $0) }
        return candidates.first { contains($0, time: time) }
    }

    static func contains(_ segment: PlayerControlsOverlay.ActiveSkipSegment, time: TimeInterval) -> Bool {
        time >= max(segment.startSeconds, visibleFloorSeconds)
            && time < segment.endSeconds - hideBeforeEndSeconds
    }
}
