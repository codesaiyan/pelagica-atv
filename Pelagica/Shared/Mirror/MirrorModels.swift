//
//  MirrorModels.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

nonisolated struct MirrorItemRecord: Sendable {
    let id: String
    let dto: Data
    let parentID: String?
    let libraryID: String?
    let seriesID: String?
    let seasonID: String?
    let itemType: String
    let name: String
    let originalTitle: String?
    let sortName: String
    let indexNumber: Int?
    let parentIndexNumber: Int?
    let productionYear: Int?
    let premiereDate: Double?
    let runtimeTicks: Int?
    let dateCreated: Double?
    let played: Bool
    let playbackPositionTicks: Int
    let playCount: Int
    let isFavorite: Bool
    let unplayedItemCount: Int?
    let primaryTag: String?
    let backdropTag: String?
    let thumbTag: String?
    let logoTag: String?
    let seriesPrimaryTag: String?
    let parentBackdropItemID: String?
    let parentBackdropTag: String?
    let parentThumbItemID: String?
    let parentThumbTag: String?
    let overview: String?
    let isVirtual: Bool
    let seriesName: String?
    let seriesStatus: String?
    let locationType: String?
    let path: String?
    let lastPlayedDate: Double?
    let resumeRank: Int?
    let nextUpRank: Int?

    init?(
        dto item: BaseItemDto,
        libraryID: String? = nil,
        flattenParentTo: String? = nil,
        resumeRank: Int? = nil,
        nextUpRank: Int? = nil,
        encoder: JSONEncoder? = nil
    ) {
        guard let itemID = item.id, !itemID.isEmpty else { return nil }
        guard let encoded = try? MirrorJSON.encode(item, using: encoder) else { return nil }

        id = itemID
        dto = encoded
        parentID = flattenParentTo ?? item.parentID
        self.libraryID = libraryID
        seriesID = item.seriesID
        seasonID = item.seasonID
        itemType = item.type?.rawValue ?? ""
        name = item.name ?? ""
        originalTitle = item.originalTitle
        sortName = item.sortName ?? item.name ?? ""
        indexNumber = item.indexNumber
        parentIndexNumber = item.parentIndexNumber
        productionYear = item.productionYear
        premiereDate = item.premiereDate?.timeIntervalSince1970
        runtimeTicks = item.runTimeTicks
        dateCreated = item.dateCreated?.timeIntervalSince1970
        let userData = item.userData
        played = userData?.isPlayed == true
        playbackPositionTicks = userData?.playbackPositionTicks ?? 0
        playCount = userData?.playCount ?? 0
        isFavorite = userData?.isFavorite == true
        unplayedItemCount = userData?.unplayedItemCount
        primaryTag = item.imageTags?["Primary"]
        backdropTag = item.backdropImageTags?.first ?? item.parentBackdropImageTags?.first
        thumbTag = item.imageTags?["Thumb"] ?? item.parentThumbImageTag
        logoTag = item.imageTags?["Logo"] ?? item.parentLogoImageTag
        seriesPrimaryTag = item.seriesPrimaryImageTag ?? item.parentPrimaryImageTag
        parentBackdropItemID = item.parentBackdropItemID
        parentBackdropTag = item.parentBackdropImageTags?.first
        parentThumbItemID = item.parentThumbItemID
        parentThumbTag = item.parentThumbImageTag
        overview = item.overview
        isVirtual = item.locationType == .virtual
        seriesName = item.seriesName
        seriesStatus = item.status
        locationType = item.locationType?.rawValue
        path = item.path
        lastPlayedDate = userData?.lastPlayedDate?.timeIntervalSince1970
        self.resumeRank = resumeRank
        self.nextUpRank = nextUpRank
    }
}
