//
//  MirrorLocalLeafState.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorLocalLeafState: Sendable {
    let played: Set<String>
    let inProgress: Set<String>
    let known: Set<String>
    let latestPlayed: TimeInterval?
}
