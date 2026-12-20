//
//  AuthRoute.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

enum AuthRoute: Hashable {
    case loginMethod(DiscoveredServer)
    case login(DiscoveredServer)
    case quickConnect(DiscoveredServer)
}
