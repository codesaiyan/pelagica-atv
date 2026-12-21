//
//  DetailMediaFacts.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

nonisolated struct DetailMediaFacts: Equatable {
    var tokens: [String]
    var contentRating: String?

    var isEmpty: Bool {
        tokens.isEmpty && contentRating == nil
    }
}
