//
//  HomeFocusLogic.swift
//  Pelagica
//
//  Pure focus decisions for the Home hero, showcase and rows. The UIKit stage
//  and row coordinator use these rules so the behavior can be tested without
//  a running focus system.
//

import CoreGraphics
import JellyfinAPI

nonisolated extension HomeFocusBoundaryState {
    func decision(
        fromHero: Bool,
        fromRows: Bool,
        heading: HomeFocusDirection,
        nextInHero: Bool,
        nextInRows: Bool
    ) -> HomeFocusBoundaryDecision {
        if fromHero || fromRows, blockedDirection == heading {
            return .block
        }
        if !rowsActive, fromHero, heading == .down,
           !nextInHero, canEnterRows {
            return .handoff(rowsActive: true)
        }
        if rowsActive, fromRows, heading == .upward, canExitRows {
            return .handoff(rowsActive: false)
        }
        return .allow
    }
}

nonisolated enum HomeShowcaseNavigation {
    /// The slide after the current one, wrapping at the end. A single slide has no next slide.
    static func nextSlide(in slides: [BaseItemDto], after index: Int) -> BaseItemDto? {
        guard slides.count > 1 else { return nil }
        let current = slides.indices.contains(index) ? index : 0
        return slides[(current + 1) % slides.count]
    }
}

nonisolated enum HomeRowMoveLogic {
    static func decision(
        from index: Int,
        direction: HomeFocusDirection,
        rowCount: Int
    ) -> HomeRowMoveDecision {
        switch direction {
        case .upward:
            guard index > 0 else { return .handoffToStage }
            guard index - 1 < rowCount else { return .block }
            return .move(toRow: index - 1)
        case .down:
            guard index + 1 < rowCount else { return .block }
            return .move(toRow: index + 1)
        case .left, .right:
            return .block
        }
    }

    static func nearestItemIndex(_ geometry: HomeRowMoveGeometry) -> Int {
        guard geometry.itemCount > 0 else { return 0 }
        let contentX = geometry.windowMidX - geometry.targetFrameMinX + geometry.contentOffsetX
        let stride = geometry.itemWidth + geometry.spacing
        guard stride > 0 else { return 0 }
        let raw = (contentX - geometry.horizontalInset - geometry.itemWidth / 2) / stride
        return min(max(Int(raw.rounded()), 0), geometry.itemCount - 1)
    }
}
