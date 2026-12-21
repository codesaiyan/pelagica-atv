//
//  ContinueWatchingSection.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

nonisolated struct ContinueWatchingSection {
    var title: String?
    var titleLine: ContinueWatchingTitleLine?
    var detailLine: [ContinueWatchingDetailLine]?
    var limit: Int?
}
