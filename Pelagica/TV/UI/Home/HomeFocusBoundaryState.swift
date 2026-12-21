//
//  HomeFocusBoundaryState.swift
//  Pelagica
//

import CoreGraphics

nonisolated struct HomeFocusBoundaryState: Equatable {
    var rowsActive: Bool
    var canEnterRows: Bool
    var canExitRows: Bool
    var blockedDirection: HomeFocusDirection?
}
