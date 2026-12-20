//
//  DetailCastMember.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct DetailCastMember: Identifiable {
    let id: String
    let personID: String?
    let name: String
    let character: String?
    let imageURL: URL?
}
