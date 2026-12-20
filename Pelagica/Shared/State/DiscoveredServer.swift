//
//  DiscoveredServer.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

struct DiscoveredServer: Hashable {
    let name: String
    let url: URL
}
