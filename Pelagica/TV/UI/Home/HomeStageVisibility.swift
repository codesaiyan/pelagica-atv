//
//  HomeStageVisibility.swift
//  Pelagica
//

import CoreGraphics

nonisolated struct HomeStageVisibility: Equatable {
    enum ContentStage: Equatable {
        case loading
        case rows
        case hero
        case empty
    }

    let heroAlpha: CGFloat
    let showcaseAlpha: CGFloat
    let heroInteractive: Bool
    let rowsInteractive: Bool

    static func forRowsActive(_ rowsActive: Bool) -> Self {
        Self(
            heroAlpha: rowsActive ? 0 : 1,
            showcaseAlpha: rowsActive ? 1 : 0,
            heroInteractive: !rowsActive,
            rowsInteractive: rowsActive
        )
    }

    static func contentStage(
        isLoadingConfig: Bool,
        hasRows: Bool,
        hasSlides: Bool,
        hasCurrentSlide: Bool,
        hasBrowsingItem: Bool
    ) -> ContentStage {
        if isLoadingConfig { return .loading }
        if hasRows, !hasSlides { return .rows }
        if hasCurrentSlide || hasBrowsingItem { return .hero }
        return .empty
    }
}
