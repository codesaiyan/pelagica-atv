//
//  Paths+AIOMetadata.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

/// AIOMetadata Jellyfin routes. Prefer the `/Users/{userId}` path when one exists.
nonisolated extension Paths {

    // MARK: - User-scoped reads

    /// `GET /Users/{userId}/Items`
    static func userItems(
        userID: String,
        parameters: Paths.GetItemsParameters? = nil
    ) -> Request<BaseItemDtoQueryResult> {
        var parameters = parameters
        parameters?.userID = nil
        return Request(
            path: "/Users/\(userID)/Items",
            method: "GET",
            query: parameters?.asQuery,
            id: "GetItemsByUser"
        )
    }

    /// `GET /Users/{userId}/Items/{itemId}`
    static func userItem(itemID: String, userID: String) -> Request<BaseItemDto> {
        Request(
            path: "/Users/\(userID)/Items/\(itemID)",
            method: "GET",
            id: "GetItemByUser"
        )
    }

    /// `GET /Users/{userId}/Items/Resume`
    static func userResumeItems(
        userID: String,
        parameters: Paths.GetResumeItemsParameters? = nil
    ) -> Request<BaseItemDtoQueryResult> {
        var parameters = parameters
        parameters?.userID = nil
        return Request(
            path: "/Users/\(userID)/Items/Resume",
            method: "GET",
            query: parameters?.asQuery,
            id: "GetResumeItemsByUser"
        )
    }

    /// `GET /Users/{userId}/Views`
    static func userViews(
        userID: String,
        parameters: Paths.GetUserViewsParameters? = nil
    ) -> Request<BaseItemDtoQueryResult> {
        var parameters = parameters
        parameters?.userID = nil
        return Request(
            path: "/Users/\(userID)/Views",
            method: "GET",
            query: parameters?.asQuery,
            id: "GetUserViewsByUser"
        )
    }

    /// `GET /Users/{userId}/Items/{itemId}/UserData`
    static func userItemData(itemID: String, userID: String) -> Request<UserItemDataDto> {
        Request(
            path: "/Users/\(userID)/Items/\(itemID)/UserData",
            method: "GET",
            id: "GetItemUserDataByUser"
        )
    }

    /// `GET /Users/{userId}`
    static func user(userID: String) -> Request<UserDto> {
        Request(
            path: "/Users/\(userID)",
            method: "GET",
            id: "GetUserByID"
        )
    }

    /// `GET /Users/{userId}/Images/Primary`
    static func userPrimaryImage(userID: String, tag: String? = nil) -> Request<Data> {
        let query: [(String, String?)]? = tag.map { [("tag", $0)] }
        return Request(
            path: "/Users/\(userID)/Images/Primary",
            method: "GET",
            query: query,
            id: "GetUserPrimaryImage"
        )
    }

    // MARK: - User-scoped writes

    /// `POST /Users/{userId}/FavoriteItems/{itemId}`
    static func markUserFavorite(itemID: String, userID: String) -> Request<UserItemDataDto> {
        Request(
            path: "/Users/\(userID)/FavoriteItems/\(itemID)",
            method: "POST",
            id: "MarkFavoriteItemByUser"
        )
    }

    /// `DELETE /Users/{userId}/FavoriteItems/{itemId}`
    static func unmarkUserFavorite(itemID: String, userID: String) -> Request<UserItemDataDto> {
        Request(
            path: "/Users/\(userID)/FavoriteItems/\(itemID)",
            method: "DELETE",
            id: "UnmarkFavoriteItemByUser"
        )
    }

    /// `POST /Users/{userId}/PlayedItems/{itemId}`
    static func markUserPlayed(itemID: String, userID: String) -> Request<UserItemDataDto> {
        Request(
            path: "/Users/\(userID)/PlayedItems/\(itemID)",
            method: "POST",
            id: "MarkPlayedItemByUser"
        )
    }

    /// `DELETE /Users/{userId}/PlayedItems/{itemId}`
    static func unmarkUserPlayed(itemID: String, userID: String) -> Request<UserItemDataDto> {
        Request(
            path: "/Users/\(userID)/PlayedItems/\(itemID)",
            method: "DELETE",
            id: "MarkUnplayedItemByUser"
        )
    }

    // MARK: - Playback reports

    /// `POST /PlayingItems/{itemId}`
    static func reportPlaybackStart(itemID: String, body: PlaybackStateInfo? = nil) -> Request<Void> {
        Request(
            path: "/PlayingItems/\(itemID)",
            method: "POST",
            body: body,
            id: "ReportPlaybackStart"
        )
    }

    /// `POST /PlayingItems/{itemId}/Progress`
    static func reportPlaybackProgress(itemID: String, body: PlaybackStateInfo? = nil) -> Request<Void> {
        Request(
            path: "/PlayingItems/\(itemID)/Progress",
            method: "POST",
            body: body,
            id: "ReportPlaybackProgress"
        )
    }

    /// `DELETE /PlayingItems/{itemId}`
    static func reportPlaybackStopped(itemID: String, body: PlaybackStopInfo? = nil) -> Request<Void> {
        Request(
            path: "/PlayingItems/\(itemID)",
            method: "DELETE",
            body: body,
            id: "ReportPlaybackStopped"
        )
    }

    // MARK: - Media sources

    /// `GET /Items/{itemId}/MediaSources`
    static func getItemMediaSources(itemID: String) -> Request<[MediaSourceInfo]> {
        Request(path: "/Items/\(itemID)/MediaSources", method: "GET", id: "GetItemMediaSources")
    }
}
