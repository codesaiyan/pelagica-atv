//
//  MirrorModels.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorCastMember: Equatable, Sendable {
    let id: String?
    let name: String?
    let role: String?
    let imageTag: String?

    init(id: String?, name: String?, role: String?, imageTag: String?) {
        self.id = id
        self.name = name
        self.role = role
        self.imageTag = imageTag
    }

    init?(row: Row) {
        let id: String? = row["person_id"]
        let name: String? = row["name"]
        let role: String? = row["role"]
        let imageTag: String? = row["image_tag"]
        guard id != nil || name != nil else { return nil }
        self.id = id
        self.name = name
        self.role = role
        self.imageTag = imageTag
    }
}

nonisolated struct MirrorItemRecord: Sendable {
    let id: String
    let dto: Data
    let parentID: String?
    let libraryID: String?
    let seriesID: String?
    let seasonID: String?
    let itemType: String
    let originalTitle: String?
    let sortName: String
    let indexNumber: Int?
    let parentIndexNumber: Int?
    let runtimeTicks: Int?
    let dateCreated: Double?
    let played: Bool
    let playbackPositionTicks: Int
    let playCount: Int
    let isFavorite: Bool
    let unplayedItemCount: Int?
    let locationType: String?
    let lastPlayedDate: Double?
    let resumeRank: Int?
    let nextUpRank: Int?
    let cast: [MirrorCastMember]?

    init?(
        dto item: BaseItemDto,
        libraryID: String? = nil,
        flattenParentTo: String? = nil,
        resumeRank: Int? = nil,
        nextUpRank: Int? = nil,
        encoder: JSONEncoder? = nil
    ) {
        guard let itemID = item.id, !itemID.isEmpty else { return nil }
        guard let encoded = encodeMirrorDTO(item, itemID: itemID, encoder: encoder) else { return nil }

        id = itemID
        dto = encoded
        parentID = flattenParentTo ?? item.parentID
        self.libraryID = libraryID
        seriesID = item.seriesID
        seasonID = item.seasonID
        itemType = item.type?.rawValue ?? ""
        originalTitle = item.originalTitle
        sortName = item.sortName ?? item.name ?? ""
        indexNumber = item.indexNumber
        parentIndexNumber = item.parentIndexNumber
        runtimeTicks = item.runTimeTicks
        dateCreated = item.dateCreated?.timeIntervalSince1970
        let userData = item.userData
        played = userData?.isPlayed == true
        playbackPositionTicks = userData?.playbackPositionTicks ?? 0
        playCount = userData?.playCount ?? 0
        isFavorite = userData?.isFavorite == true
        unplayedItemCount = userData?.unplayedItemCount
        locationType = item.locationType?.rawValue
        lastPlayedDate = userData?.lastPlayedDate?.timeIntervalSince1970
        cast = item.people?.map { person in
            MirrorCastMember(
                id: person.id,
                name: person.name,
                role: person.role,
                imageTag: person.primaryImageTag
            )
        }
        self.resumeRank = resumeRank
        self.nextUpRank = nextUpRank
    }
}

private nonisolated func encodeMirrorDTO(
    _ item: BaseItemDto,
    itemID: String,
    encoder: JSONEncoder?
) -> Data? {
    var mirrorItem = item.withoutMediaSources()
    let sourceUserData = item.userData
    let hasExtraUserData = sourceUserData?.isLikes != nil
        || sourceUserData?.playedPercentage != nil
        || sourceUserData?.rating != nil
    let keyDiffers = sourceUserData?.key != nil && sourceUserData?.key != itemID
    if hasExtraUserData || keyDiffers {
        let preservedKey = keyDiffers ? (sourceUserData?.key ?? itemID) : itemID
        mirrorItem.userData = UserItemDataDto(
            isLikes: sourceUserData?.isLikes,
            key: preservedKey,
            playedPercentage: sourceUserData?.playedPercentage,
            rating: sourceUserData?.rating
        )
    } else {
        mirrorItem.userData = nil
    }
    mirrorItem.people = nil
    return try? MirrorJSON.encode(mirrorItem, using: encoder)
}
