import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Artwork policy")
struct ArtworkPolicyTests {
    private let posterAspectRatio: CGFloat = 2.0 / 3.0
    private let landscapeAspectRatio: CGFloat = 16.0 / 9.0

    private func makeClient() -> JellyfinClient {
        JellyfinClient(configuration: .init(
            url: URL(string: "https://example.test")!,
            accessToken: "token",
            client: "Pelagica tvOS",
            deviceName: "Apple TV",
            deviceID: "test-device",
            version: "1.0"
        ))
    }

    @Test func cardArtworkPolicyBuildsPosterAndLandscapeURLs() throws {
        var movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        movie.imageTags = ["Primary": "primary-tag"]
        movie.backdropImageTags = ["backdrop-tag"]
        let client = makeClient()

        let poster = try #require(CardArtworkPolicy.posterURL(
            for: movie,
            client: client,
            width: 100,
            displayScale: 2,
            aspectRatio: posterAspectRatio
        ))
        let posterText = poster.absoluteString
        #expect(posterText.contains("/Items/movie-1/Images/Primary"))
        #expect(posterText.contains("tag=primary-tag"))
        #expect(posterText.contains("maxWidth=240"))
        #expect(posterText.contains("maxHeight=320"))

        let landscape = try #require(CardArtworkPolicy.landscapeURL(
            for: movie,
            client: client,
            width: 320,
            displayScale: 2,
            aspectRatio: landscapeAspectRatio
        ))
        let landscapeText = landscape.absoluteString
        #expect(landscapeText.contains("/Items/movie-1/Images/Backdrop"))
        #expect(landscapeText.contains("fillWidth=640"))
        #expect(CardArtworkPolicy.posterURL(
            for: movie, client: nil, width: 100, displayScale: 2,
            aspectRatio: posterAspectRatio
        ) == nil)
        #expect(CardArtworkPolicy.landscapeURL(
            for: movie, client: nil, width: 320, displayScale: 2,
            aspectRatio: landscapeAspectRatio
        ) == nil)
    }

    @Test func cardArtworkPolicyHandlesMissingIDsAndTags() {
        let client = makeClient()
        let noID = BaseItemDto(name: "No ID", type: .movie)
        #expect(CardArtworkPolicy.posterURL(
            for: noID, client: client, width: 100, displayScale: 1,
            aspectRatio: posterAspectRatio
        ) == nil)
        #expect(CardArtworkPolicy.landscapeURL(
            for: noID, client: client, width: 100, displayScale: 1,
            aspectRatio: landscapeAspectRatio
        ) == nil)

        let movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        let poster = CardArtworkPolicy.posterURL(
            for: movie, client: client, width: 100, displayScale: 1,
            aspectRatio: posterAspectRatio
        )
        #expect(poster?.absoluteString.contains("/Items/movie-1/Images/Primary") == true)
        #expect(poster?.absoluteString.contains("tag=") == false)
        #expect(CardArtworkPolicy.landscapeURL(
            for: movie, client: client, width: 100, displayScale: 1,
            aspectRatio: landscapeAspectRatio
        ) == nil)
    }

    @Test func cardArtworkPolicyUsesParentBackdropForEpisodes() throws {
        var episode = BaseItemDto(id: "episode-1", name: "Episode", type: .episode)
        episode.parentBackdropItemID = "series-1"
        episode.parentBackdropImageTags = ["parent-tag"]
        let url = try #require(CardArtworkPolicy.landscapeURL(
            for: episode,
            client: makeClient(),
            width: 100,
            displayScale: 1.5,
            aspectRatio: landscapeAspectRatio
        ))
        let text = url.absoluteString
        #expect(text.contains("/Items/series-1/Images/Backdrop"))
        #expect(text.contains("tag=parent-tag"))
        #expect(text.contains("fillWidth=150"))
        #expect(text.contains("fillHeight=84"))
    }

    @Test func cardArtworkPolicyRoundsAndBucketsPixels() throws {
        var movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        movie.imageTags = ["Primary": "tag"]
        movie.backdropImageTags = ["backdrop"]
        let client = makeClient()

        let poster = try #require(CardArtworkPolicy.posterURL(
            for: movie,
            client: client,
            width: 100,
            displayScale: 1.5,
            aspectRatio: posterAspectRatio
        ))
        #expect(poster.absoluteString.contains("maxWidth=160"))
        #expect(poster.absoluteString.contains("maxHeight=240"))

        let landscape = try #require(CardArtworkPolicy.landscapeURL(
            for: movie,
            client: client,
            width: 100,
            displayScale: 1.5,
            aspectRatio: landscapeAspectRatio
        ))
        #expect(landscape.absoluteString.contains("fillWidth=150"))
        #expect(landscape.absoluteString.contains("fillHeight=84"))
    }

    @Test func personAndProfileArtworkUsePrimaryImageTag() throws {
        let client = makeClient()
        let person = BaseItemDto(id: "person-1", imageTags: ["Primary": "person-tag"])
        let personURL = try #require(PersonDetailArtwork.portraitURL(
            for: person,
            personID: "person-1",
            client: client,
            width: 352,
            height: 352
        ))
        let personText = personURL.absoluteString
        #expect(personText.contains("/Items/person-1/Images/Primary"))
        #expect(personText.contains("tag=person-tag"))
        #expect(personText.contains("fillWidth=352"))
        #expect(personText.contains("fillHeight=352"))
        #expect(PersonDetailArtwork.portraitURL(
            for: nil, personID: "person-1", client: client, width: 352, height: 352
        ) == nil)
        #expect(PersonDetailArtwork.portraitURL(
            for: BaseItemDto(id: "person-2"), personID: "person-2", client: client,
            width: 352, height: 352
        ) == nil)
        #expect(PersonDetailArtwork.portraitURL(
            for: person, personID: "person-1", client: nil, width: 352, height: 352
        ) == nil)

        let user = UserDto(id: "user-1", name: "User", primaryImageTag: "user-tag")
        let userURL = try #require(ProfileArtwork.userImageURL(user: user, client: client))
        #expect(userURL.absoluteString.contains("/Users/user-1/Images/Primary"))
        #expect(userURL.absoluteString.contains("userId=") == false)
        #expect(userURL.absoluteString.contains("tag=user-tag"))
        #expect(ProfileArtwork.userImageURL(
            user: UserDto(id: "user-2", name: "No Image"), client: client
        ) == nil)
        #expect(ProfileArtwork.userImageURL(user: nil, client: client) == nil)
        #expect(ProfileArtwork.userImageURL(user: user, client: nil) == nil)
    }
}
