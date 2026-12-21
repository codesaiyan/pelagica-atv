import Foundation
import Testing
@testable import Pelagica

@Suite("Detail rating policy")
struct DetailRatingPolicyTests {
    @Test func hasRatingsChecksEitherValue() {
        #expect(!DetailRatingPolicy.hasRatings(community: nil, critics: nil))
        #expect(DetailRatingPolicy.hasRatings(community: 8, critics: nil))
        #expect(DetailRatingPolicy.hasRatings(community: nil, critics: 80))
        #expect(DetailRatingPolicy.hasRatings(community: 8, critics: 80))
    }

    @Test func formatsCommunityAndCriticsValues() {
        #expect(DetailRatingPolicy.communityValue(0) == 0.formatted(.number.precision(.fractionLength(1))))
        let rounded = DetailRatingPolicy.communityValue(8.456)
        #expect(rounded == 8.456.formatted(.number.precision(.fractionLength(1))))
        #expect(DetailRatingPolicy.criticsValue(84.4) == "84%")
        #expect(DetailRatingPolicy.criticsValue(0) == "0%")
        #expect(DetailRatingPolicy.criticsValue(60) == "60%")
        #expect(DetailRatingPolicy.criticsValue(100) == "100%")
    }

    @Test func accessibilityLabelsUseFormattedValues() {
        #expect(
            DetailRatingPolicy.communityAccessibilityLabel(8)
                == "\(DetailStrings.communityRating), \(DetailRatingPolicy.communityValue(8))"
        )
        #expect(
            DetailRatingPolicy.criticsAccessibilityLabel(84)
                == "\(DetailStrings.criticsRating), \(DetailRatingPolicy.criticsValue(84))"
        )
    }

    @Test func freshCriticsUsesSixtyThreshold() {
        #expect(!DetailRatingPolicy.isFreshCritics(-1))
        #expect(!DetailRatingPolicy.isFreshCritics(0))
        #expect(!DetailRatingPolicy.isFreshCritics(59.9))
        #expect(DetailRatingPolicy.isFreshCritics(60))
        #expect(DetailRatingPolicy.isFreshCritics(100))
    }
}
