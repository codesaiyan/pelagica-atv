//
//  ConnectionError.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

enum ConnectionError: LocalizedError {
    case invalidAddress
    case noAccessToken

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            "Enter a valid server address."
        case .noAccessToken:
            "The server did not return an access token."
        }
    }
}
