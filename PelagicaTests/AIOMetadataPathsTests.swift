import Foundation
import Get
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite
struct AIOMetadataPathsTests {
    private func queryValue<Response>(_ request: Request<Response>, key: String) -> String? {
        request.query?.first { $0.0 == key }?.1
    }

    @Test func testUserScopedReadsUseUserPath() {
        let items = Paths.userItems(
            userID: "user-1",
            parameters: .init(userID: "user-1", limit: 5)
        )
        #expect(items.url?.path == "/Users/user-1/Items")
        #expect(items.method == .get)
        #expect(queryValue(items, key: "userId") == nil)
        #expect(queryValue(items, key: "limit") == "5")

        let item = Paths.userItem(itemID: "item-1", userID: "user-1")
        #expect(item.url?.path == "/Users/user-1/Items/item-1")
        #expect(item.method == .get)

        let resume = Paths.userResumeItems(
            userID: "user-1",
            parameters: .init(userID: "user-1", limit: 10)
        )
        #expect(resume.url?.path == "/Users/user-1/Items/Resume")
        #expect(queryValue(resume, key: "userId") == nil)
        #expect(queryValue(resume, key: "limit") == "10")

        let views = Paths.userViews(
            userID: "user-1",
            parameters: .init(userID: "user-1", isIncludeHidden: true)
        )
        #expect(views.url?.path == "/Users/user-1/Views")
        #expect(queryValue(views, key: "userId") == nil)
        #expect(queryValue(views, key: "includeHidden") == "true")

        let userData = Paths.userItemData(itemID: "item-1", userID: "user-1")
        #expect(userData.url?.path == "/Users/user-1/Items/item-1/UserData")
        #expect(userData.method == .get)

        let user = Paths.user(userID: "user-1")
        #expect(user.url?.path == "/Users/user-1")
        #expect(user.method == .get)

        let image = Paths.userPrimaryImage(userID: "user-1", tag: "tag-1")
        #expect(image.url?.path == "/Users/user-1/Images/Primary")
        #expect(queryValue(image, key: "tag") == "tag-1")
        #expect(queryValue(image, key: "userId") == nil)
    }

    @Test func testUserScopedWritesUseUserPath() {
        let favorite = Paths.markUserFavorite(itemID: "item-1", userID: "user-1")
        #expect(favorite.url?.path == "/Users/user-1/FavoriteItems/item-1")
        #expect(favorite.method == .post)

        let unfavorite = Paths.unmarkUserFavorite(itemID: "item-1", userID: "user-1")
        #expect(unfavorite.url?.path == "/Users/user-1/FavoriteItems/item-1")
        #expect(unfavorite.method == .delete)

        let played = Paths.markUserPlayed(itemID: "item-1", userID: "user-1")
        #expect(played.url?.path == "/Users/user-1/PlayedItems/item-1")
        #expect(played.method == .post)

        let unplayed = Paths.unmarkUserPlayed(itemID: "item-1", userID: "user-1")
        #expect(unplayed.url?.path == "/Users/user-1/PlayedItems/item-1")
        #expect(unplayed.method == .delete)
    }

    @Test func testPlaybackReportsUsePlayingItems() {
        let state = PlaybackStateInfo(itemID: "item-1", positionTicks: 42)
        let started = Paths.reportPlaybackStart(itemID: "item-1", body: state)
        #expect(started.url?.path == "/PlayingItems/item-1")
        #expect(started.method == .post)
        #expect(started.body != nil)

        let progress = Paths.reportPlaybackProgress(itemID: "item-1", body: state)
        #expect(progress.url?.path == "/PlayingItems/item-1/Progress")
        #expect(progress.method == .post)
        #expect(progress.body != nil)

        let info = PlaybackStopInfo(itemID: "item-1", positionTicks: 42)
        let stopped = Paths.reportPlaybackStopped(itemID: "item-1", body: info)
        #expect(stopped.url?.path == "/PlayingItems/item-1")
        #expect(stopped.method == .delete)
        #expect(stopped.body != nil)
    }

    @Test func testMediaSourcesPath() {
        let request = Paths.getItemMediaSources(itemID: "item-1")
        #expect(request.url?.path == "/Items/item-1/MediaSources")
        #expect(request.method == .get)
    }
}
