//
//  VideoPlayerStage.swift
//  Pelagica
//

import Foundation

/// Pure stage choice for the full-screen player.
nonisolated enum VideoPlayerStage: Equatable {
    case failed
    case controls
    case loading

    static func stage(didFailToResolve: Bool, isLoaded: Bool) -> VideoPlayerStage {
        if didFailToResolve { return .failed }
        return isLoaded ? .controls : .loading
    }
}
