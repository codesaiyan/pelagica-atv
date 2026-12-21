//
//  PersonDetailArtwork.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Picks and builds the portrait artwork for a person page.
nonisolated enum PersonDetailArtwork {
    static func portraitSource(for person: BaseItemDto?, personID: String) -> ItemImages.Source? {
        guard let tag = person?.imageTags?["Primary"] else { return nil }
        return ItemImages.Source(itemID: personID, type: .primary, tag: tag)
    }

    static func portraitURL(
        for person: BaseItemDto?,
        personID: String,
        client: JellyfinClient?,
        width: Int,
        height: Int
    ) -> URL? {
        ItemImages.url(
            portraitSource(for: person, personID: personID),
            client: client,
            width: width,
            height: height
        )
    }
}
