//
//  RemainingTimeFormatter.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

nonisolated enum RemainingTimeFormatter {
    /// "23 min" without the label.
    static func shortText(duration: TimeInterval?, viewOffset: TimeInterval?) -> String? {
        guard let duration, let viewOffset, viewOffset > 0, duration > viewOffset else { return nil }
        let minutes = max(1, Int(((duration - viewOffset) / 60).rounded()))
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// "23 min left".
    static func text(duration: TimeInterval?, viewOffset: TimeInterval?) -> String? {
        shortText(duration: duration, viewOffset: viewOffset).map { "\($0) left" }
    }
}
