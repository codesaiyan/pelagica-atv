//
//  HomeHeroSeriesCache.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

@MainActor
enum HomeHeroSeriesCache {
    static var items: [String: BaseItemDto] = [:]
}
