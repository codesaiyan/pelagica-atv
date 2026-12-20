//
//  MirrorLog.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated enum MirrorLog {
    static func error(_ error: Error) {
        print("Pelagica mirror: \(error)")
    }
}
