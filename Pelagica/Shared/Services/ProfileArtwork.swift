//
//  ProfileArtwork.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

/// Builds the signed profile image URL used by profile and settings views.
nonisolated enum ProfileArtwork {
    static func userImageURL(user: UserDto?, client: JellyfinClient?) -> URL? {
        guard let user,
              let id = user.id,
              let tag = user.primaryImageTag,
              let client else { return nil }
        let request = Paths.getUserImage(parameters: Paths.GetUserImageParameters(
            userID: id,
            tag: tag
        ))
        return client.url(with: request, queryAPIKey: true)
    }
}
