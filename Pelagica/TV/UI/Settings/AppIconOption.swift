//
//  AppIconOption.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct AppIconOption: Identifiable {
    let name: String?
    let assetName: String
    let label: String

    var id: String { name ?? "default" }
}
