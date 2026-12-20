//
//  MirrorDatabaseError.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated enum MirrorDatabaseError: Error {
    case openFailed(String)
}
