//
//  UserStateWriteRequest.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

struct UserStateWriteRequest: Sendable {
    let dtos: [BaseItemDto]
    let resume: [BaseItemDto]
    let sinceMillis: Int64
    let nowMillis: Int64
    let skip: Set<String>
}
