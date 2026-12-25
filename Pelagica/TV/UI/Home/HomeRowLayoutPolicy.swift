//
//  HomeRowLayoutPolicy.swift
//  Pelagica
//
//  Pure layout rules for home row margins and the leading focus guard.
//

import CoreGraphics

nonisolated enum HomeRowLayoutPolicy {
    /// Every row keeps left swipes inside the row, including during fast scrolling.
    static func usesLeadingFocusGuard(for kind: HomeRowKind) -> Bool {
        switch kind {
        case .poster, .continueStyle:
            true
        }
    }

    /// Continue Watching releases its guard once the first card settles, so a
    /// deliberate left swipe can still reveal the sidebar.
    static func releasesLeadingGuardAfterSettle(for kind: HomeRowKind) -> Bool {
        switch kind {
        case .poster:
            false
        case .continueStyle:
            true
        }
    }

    static let continueGuardReleaseDelay: Duration = .milliseconds(300)

    /// Places the invisible guard one rail spacing left of the first card, so
    /// the card positions do not move.
    static func guardLeadingInset(leadingInset: CGFloat, spacing: CGFloat, guardWidth: CGFloat) -> CGFloat {
        max(0, leadingInset - spacing - guardWidth)
    }

    /// Matches the trailing focus room to the row's leading screen position.
    static func rowEdgeInset(screenOrigin: CGFloat, leadingInset: CGFloat) -> CGFloat {
        screenOrigin + leadingInset
    }

    /// Adds the extra title gap that taller poster artwork needs when focus
    /// scaling lifts it above the shorter Continue Watching artwork.
    static func posterTitleSpacing(
        baseSpacing: CGFloat,
        posterHeight: CGFloat,
        continueHeight: CGFloat,
        focusScale: CGFloat
    ) -> CGFloat {
        baseSpacing + max(0, (posterHeight - continueHeight) * (focusScale - 1) / 2)
    }

    /// The last poster gets the extra trailing room only when there is no See All card.
    static func posterEndInset(index: Int, shownCount: Int, hasSeeAll: Bool, edgeInset: CGFloat) -> CGFloat {
        guard !hasSeeAll, shownCount > 0, index == shownCount - 1 else { return 0 }
        return edgeInset
    }

    /// The last landscape card in a Continue Watching row gets the extra trailing room.
    static func continueEndInset(index: Int, itemCount: Int, edgeInset: CGFloat) -> CGFloat {
        guard itemCount > 0, index == itemCount - 1 else { return 0 }
        return edgeInset
    }
}
