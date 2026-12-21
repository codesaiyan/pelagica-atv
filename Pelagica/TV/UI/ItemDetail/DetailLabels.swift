//
//  DetailLabels.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure label fallbacks for detail rows and controls.
nonisolated enum DetailLabels {
    static func seasonTitle(for season: BaseItemDto) -> String {
        if let name = season.name, !name.isEmpty {
            return name
        }
        if let index = season.indexNumber {
            return "\(DetailStrings.seasonTitle) \(index)"
        }
        return DetailStrings.seasonTitle
    }
}
