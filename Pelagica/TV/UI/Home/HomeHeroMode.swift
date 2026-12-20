//
//  HomeHeroMode.swift
//  Pelagica
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

enum HomeHeroMode {
    /// The hero fills the screen with the featured titles.
    case showcase
    /// Focus is in the rows and the hero follows the focused card.
    case browsing
}
