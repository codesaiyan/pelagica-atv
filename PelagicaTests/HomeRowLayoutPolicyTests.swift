import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Home row layout policy")
struct HomeRowLayoutPolicyTests {
    private let poster: HomeRowKind = .poster(detailText: { _ in "" })
    private let continueStyle: HomeRowKind = .continueStyle(titleLine: nil, detailLines: nil)

    @Test("poster rows guard the leading edge")
    func posterRowsGuardLeadingEdge() {
        #expect(HomeRowLayoutPolicy.usesLeadingFocusGuard(for: poster))
    }

    @Test("Continue Watching also guards fast leading swipes")
    func continueWatchingGuardsLeadingEdge() {
        #expect(HomeRowLayoutPolicy.usesLeadingFocusGuard(for: continueStyle))
    }

    @Test("only Continue Watching releases the guard after settling")
    func onlyContinueWatchingReleasesGuard() {
        #expect(HomeRowLayoutPolicy.releasesLeadingGuardAfterSettle(for: continueStyle))
        #expect(!HomeRowLayoutPolicy.releasesLeadingGuardAfterSettle(for: poster))
    }

    @Test("leading guard keeps the first card in place")
    func leadingGuardKeepsCardPosition() {
        let inset = HomeRowLayoutPolicy.guardLeadingInset(
            leadingInset: 80,
            spacing: 24,
            guardWidth: 2
        )
        #expect(inset == 54)
        #expect(inset + 2 + 24 == 80)
    }

    @Test("leading guard clamps when there is no room")
    func leadingGuardClamps() {
        #expect(
            HomeRowLayoutPolicy.guardLeadingInset(
                leadingInset: 20,
                spacing: 24,
                guardWidth: 2
            ) == 0
        )
    }

    @Test("row edge inset matches screen origin plus leading inset")
    func rowEdgeInset() {
        #expect(HomeRowLayoutPolicy.rowEdgeInset(screenOrigin: 80, leadingInset: 80) == 160)
        #expect(HomeRowLayoutPolicy.rowEdgeInset(screenOrigin: 0, leadingInset: 80) == 80)
    }

    @Test("poster title gap compensates for focus scaling height")
    func posterTitleGapCompensatesForFocusScaling() {
        let spacing = HomeRowLayoutPolicy.posterTitleSpacing(
            baseSpacing: 8,
            posterHeight: 320,
            continueHeight: 180,
            focusScale: 1.07
        )
        #expect(abs(spacing - 12.9) < 0.001)
    }

    @Test("last poster gets trailing room when there is no See All card")
    func posterEndInsetWithoutSeeAll() {
        #expect(
            HomeRowLayoutPolicy.posterEndInset(
                index: 0,
                shownCount: 3,
                hasSeeAll: false,
                edgeInset: 160
            ) == 0
        )
        #expect(
            HomeRowLayoutPolicy.posterEndInset(
                index: 2,
                shownCount: 3,
                hasSeeAll: false,
                edgeInset: 160
            ) == 160
        )
    }

    @Test("See All card gets the trailing room instead of the last poster")
    func posterEndInsetWithSeeAll() {
        #expect(
            HomeRowLayoutPolicy.posterEndInset(
                index: 2,
                shownCount: 3,
                hasSeeAll: true,
                edgeInset: 160
            ) == 0
        )
    }

    @Test("last Continue Watching card gets trailing room")
    func continueEndInset() {
        #expect(
            HomeRowLayoutPolicy.continueEndInset(
                index: 0,
                itemCount: 2,
                edgeInset: 160
            ) == 0
        )
        #expect(
            HomeRowLayoutPolicy.continueEndInset(
                index: 1,
                itemCount: 2,
                edgeInset: 160
            ) == 160
        )
    }

    @Test("empty rows do not get trailing room")
    func emptyRowsHaveNoEndInset() {
        #expect(
            HomeRowLayoutPolicy.posterEndInset(
                index: 0,
                shownCount: 0,
                hasSeeAll: false,
                edgeInset: 160
            ) == 0
        )
        #expect(
            HomeRowLayoutPolicy.continueEndInset(
                index: 0,
                itemCount: 0,
                edgeInset: 160
            ) == 0
        )
    }
}
