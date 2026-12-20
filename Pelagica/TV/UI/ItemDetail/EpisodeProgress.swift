//
//  EpisodeProgress.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

struct EpisodeProgress: Equatable {
    let watched: Int
    let total: Int

    var fraction: Double {
        total > 0 ? Double(watched) / Double(total) : 0
    }

    var isComplete: Bool {
        total > 0 && watched >= total
    }
}
