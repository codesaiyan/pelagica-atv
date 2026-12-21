//
//  HomeFocusBoundaryDecision.swift
//  Pelagica
//

import CoreGraphics

nonisolated enum HomeFocusBoundaryDecision: Equatable {
    case allow
    case block
    case handoff(rowsActive: Bool)
}
