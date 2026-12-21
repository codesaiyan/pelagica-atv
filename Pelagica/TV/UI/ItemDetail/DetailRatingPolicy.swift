//
//  DetailRatingPolicy.swift
//  Pelagica
//

import Foundation

/// Pure rating labels and icon choices for detail and hero ratings.
nonisolated enum DetailRatingPolicy {
    static func hasRatings(community: Double?, critics: Double?) -> Bool {
        community != nil || critics != nil
    }

    static func communityValue(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    static func criticsValue(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0))))%"
    }

    static func communityAccessibilityLabel(_ value: Double) -> String {
        "\(DetailStrings.communityRating), \(communityValue(value))"
    }

    static func criticsAccessibilityLabel(_ value: Double) -> String {
        "\(DetailStrings.criticsRating), \(criticsValue(value))"
    }

    static func isFreshCritics(_ value: Double) -> Bool {
        value >= 60
    }
}
