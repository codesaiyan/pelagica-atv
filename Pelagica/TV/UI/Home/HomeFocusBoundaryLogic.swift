//
//  HomeFocusBoundaryLogic.swift
//  Pelagica
//

import CoreGraphics

nonisolated enum HomeFocusBoundaryLogic {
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
