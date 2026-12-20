//
//  HomeFocusLogic.swift
//  Pelagica
//
//  Pure focus decisions for the Home hero, showcase and rows. The UIKit stage
//  and row coordinator use these rules so the behavior can be tested without
//  a running focus system.
//

import CoreGraphics

enum HomeFocusDirection: Equatable {
    case upward
    case down
    case left
    case right
}

struct HomeFocusBoundaryState: Equatable {
    var rowsActive: Bool
    var canEnterRows: Bool
    var canExitRows: Bool
    var blockedDirection: HomeFocusDirection?
}

enum HomeFocusBoundaryDecision: Equatable {
    case allow
    case block
    case handoff(rowsActive: Bool)
}

extension HomeFocusBoundaryState {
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

enum HomeFocusBoundaryLogic {
    /// Returns the rows-active state to hand off to, or nil when this input
    /// is not a hero/rows boundary move.
    static func boundaryHandoff(
        state: HomeFocusBoundaryState,
        focusedInHero: Bool,
        focusedInRows: Bool,
        heading: HomeFocusDirection
    ) -> Bool? {
        if state.blockedDirection == heading { return nil }
        if !state.rowsActive, heading == .down, state.canEnterRows, focusedInHero {
            return true
        }
        if state.rowsActive, heading == .upward, state.canExitRows, focusedInRows {
            return false
        }
        return nil
    }
}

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

enum HomeRowMoveDecision: Equatable {
    case handoffToStage
    case block
    case move(toRow: Int)
}

struct HomeRowMoveGeometry {
    let windowMidX: CGFloat
    let targetFrameMinX: CGFloat
    let contentOffsetX: CGFloat
    let horizontalInset: CGFloat
    let itemWidth: CGFloat
    let spacing: CGFloat
    let itemCount: Int
}

enum HomeRowMoveLogic {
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
