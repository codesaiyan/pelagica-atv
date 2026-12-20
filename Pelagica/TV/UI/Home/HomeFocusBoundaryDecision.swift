//
//  HomeFocusBoundaryDecision.swift
//  Pelagica
//

import CoreGraphics

enum HomeFocusBoundaryDecision: Equatable {
    case allow
    case block
    case handoff(rowsActive: Bool)
}
