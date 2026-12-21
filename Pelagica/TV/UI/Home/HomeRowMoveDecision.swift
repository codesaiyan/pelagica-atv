//
//  HomeRowMoveDecision.swift
//  Pelagica
//

import CoreGraphics

nonisolated enum HomeRowMoveDecision: Equatable {
    case handoffToStage
    case block
    case move(toRow: Int)
}
