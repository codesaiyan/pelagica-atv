import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct TrackPreferencesTests {
    @Test func testNilUserHasNoPreferences() {
        #expect(TrackPreferences(userID: nil) == nil)
    }

    @Test func testRemembersAudioAndSubtitle() throws {
        let userID = "test-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trackPreferences.\(userID)") }
        let preferences = try #require(TrackPreferences(userID: userID))
        let item = BaseItemDto(id: "movie-1", type: .movie)
        let audio = MediaStream(index: 1, language: "eng")
        let subtitle = MediaStream(index: 2, language: "eng", title: "English")

        preferences.rememberAudio(audio, for: item)
        preferences.rememberSubtitle(subtitle, for: item)

        let resolved = preferences.resolve(
            for: item,
            audioStreams: [MediaStream(index: 1, language: "eng"), MediaStream(index: 3, language: "jpn")],
            subtitleStreams: [subtitle]
        )
        #expect(resolved.audioIndex == 1)
        #expect(resolved.subtitle == TrackPreferences.SubtitleChoice.stream(2))
    }

    @Test func testRemembersSubtitlesOff() throws {
        let userID = "test-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trackPreferences.\(userID)") }
        let preferences = try #require(TrackPreferences(userID: userID))
        let item = BaseItemDto(id: "movie-1", type: .movie)
        preferences.rememberSubtitle(MediaStream(index: 2, language: "eng"), for: item)
        preferences.rememberSubtitle(nil, for: item)

        let resolved = preferences.resolve(
            for: item,
            audioStreams: [],
            subtitleStreams: [MediaStream(index: 2, language: "eng")]
        )
        #expect(resolved.subtitle == TrackPreferences.SubtitleChoice.off)
    }

    @Test func testMatchesSubtitleByLanguageAcrossEpisodes() throws {
        let userID = "test-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trackPreferences.\(userID)") }
        let preferences = try #require(TrackPreferences(userID: userID))
        let first = BaseItemDto(id: "episode-1", seriesID: "series-1", type: .episode)
        let second = BaseItemDto(id: "episode-2", seriesID: "series-1", type: .episode)
        let saved = MediaStream(index: 2, isForced: false, isHearingImpaired: false, language: "eng", title: "English")
        preferences.rememberSubtitle(saved, for: first)

        let wrong = MediaStream(index: 1, isForced: true, isHearingImpaired: false, language: "eng", title: "Other")
        let match = MediaStream(index: 5, isForced: false, isHearingImpaired: false, language: "eng", title: "English")
        let resolved = preferences.resolve(
            for: second,
            audioStreams: [],
            subtitleStreams: [wrong, match]
        )
        #expect(resolved.subtitle == TrackPreferences.SubtitleChoice.stream(5))
    }

    @Test func testUnknownItemResolvesWithoutChoices() throws {
        let userID = "test-\(UUID().uuidString)"
        defer { UserDefaults.standard.removeObject(forKey: "trackPreferences.\(userID)") }
        let preferences = try #require(TrackPreferences(userID: userID))
        let resolved = preferences.resolve(
            for: BaseItemDto(id: "unknown", type: .movie),
            audioStreams: [MediaStream(index: 1, language: "eng")],
            subtitleStreams: [MediaStream(index: 2, language: "eng")]
        )
        #expect(resolved.audioIndex == nil)
        #expect(resolved.subtitle == nil)
    }
}
