//
//  HeroLines.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI

struct HeroLines: OptionSet {
    let rawValue: Int

    static let secondaryLabel = HeroLines(rawValue: 1 << 0)
    static let facts = HeroLines(rawValue: 1 << 1)
    static let summary = HeroLines(rawValue: 1 << 2)
}
