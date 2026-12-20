//
//  HomeRowMoveDecision.swift
//  Pelagica
//

import CoreGraphics

enum HomeRowMoveDecision: Equatable {
    case handoffToStage
    case block
    case move(toRow: Int)
}
