//
//  QuickConnectInitResult.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

struct QuickConnectInitResult: Hashable {
    let code: String
    let secret: String
}
