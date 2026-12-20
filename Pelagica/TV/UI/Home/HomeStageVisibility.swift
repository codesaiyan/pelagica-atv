//
//  HomeStageVisibility.swift
//  Pelagica
//

import CoreGraphics

struct HomeStageVisibility: Equatable {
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
}
