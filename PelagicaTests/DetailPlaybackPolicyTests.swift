import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

struct DetailPlaybackPolicyTests {
    @Test func watchActionStateForUnwatchedWithoutProgress() {
        let state = DetailPlaybackPolicy.watchActionState(isPlayed: false, hasProgress: false)
        #expect(!state.isPlayed)
        #expect(!state.hasProgress)
        #expect(!state.showsBothActions)
        #expect(state.toggleSetsPlayed)
        #expect(state.icon == "checkmark.circle")
        #expect(state.title == DetailStrings.markWatched)
    }

    @Test func watchActionStateForWatchedAndInProgress() {
        let watched = DetailPlaybackPolicy.watchActionState(isPlayed: true, hasProgress: false)
        #expect(watched.isPlayed)
        #expect(!watched.showsBothActions)
        #expect(!watched.toggleSetsPlayed)
        #expect(watched.icon == "checkmark.circle.fill")
        #expect(watched.title == DetailStrings.markUnwatched)

        let inProgress = DetailPlaybackPolicy.watchActionState(isPlayed: false, hasProgress: true)
        #expect(inProgress.hasProgress)
        #expect(inProgress.showsBothActions)
        #expect(inProgress.toggleSetsPlayed)

        let watchedWithProgress = DetailPlaybackPolicy.watchActionState(isPlayed: true, hasProgress: true)
        #expect(watchedWithProgress.showsBothActions)
        #expect(watchedWithProgress.toggleSetsPlayed)
        #expect(watchedWithProgress.icon == "checkmark.circle.fill")
        #expect(watchedWithProgress.title == DetailStrings.markUnwatched)
    }

    @Test func episodeToggleFlipsPlayedState() {
        #expect(DetailPlaybackPolicy.toggledPlayedTarget(currentlyPlayed: false))
        #expect(!DetailPlaybackPolicy.toggledPlayedTarget(currentlyPlayed: true))
        #expect(DetailPlaybackPolicy.toggledPlayedTarget(
            currentlyPlayed: DetailPlaybackPolicy.toggledPlayedTarget(currentlyPlayed: false)
        ) == false)
    }

    @Test func playTargetForSeriesAndDefaultTypes() {
        let series = BaseItemDto(id: "series", name: "Series", type: .series)
        let next = episode(id: "next")
        let first = episode(id: "first")
        #expect(DetailPlaybackPolicy.playTarget(
            item: series, nextEpisode: next, episodes: [first], boxSetItems: []
        )?.id == "next")
        #expect(DetailPlaybackPolicy.playTarget(
            item: series, nextEpisode: nil, episodes: [first], boxSetItems: []
        )?.id == "first")
        #expect(DetailPlaybackPolicy.playTarget(
            item: series, nextEpisode: nil, episodes: [], boxSetItems: []
        ) == nil)

        let movie = BaseItemDto(id: "movie", name: "Movie", type: .movie)
        #expect(DetailPlaybackPolicy.playTarget(
            item: movie, nextEpisode: next, episodes: [first], boxSetItems: []
        )?.id == "movie")
    }

    @Test func playTargetForSeasonPrefersUnplayedAndFallsBack() {
        let season = BaseItemDto(id: "season", name: "Season", type: .season)
        let played = episode(id: "played", played: true)
        let unplayed = episode(id: "unplayed")
        #expect(DetailPlaybackPolicy.playTarget(
            item: season, nextEpisode: nil, episodes: [played, unplayed], boxSetItems: []
        )?.id == "unplayed")
        #expect(DetailPlaybackPolicy.playTarget(
            item: season, nextEpisode: nil, episodes: [played], boxSetItems: []
        )?.id == "played")
        #expect(DetailPlaybackPolicy.playTarget(
            item: season, nextEpisode: nil, episodes: [], boxSetItems: []
        )?.id == "season")
    }

    @Test func playTargetForBoxSetUsesNextBoxSetItem() {
        let boxSet = BaseItemDto(id: "box", name: "Box", type: .boxSet)
        let later = boxItem(id: "later", date: 20)
        let earlier = boxItem(id: "earlier", date: 10)
        #expect(DetailPlaybackPolicy.playTarget(
            item: boxSet,
            nextEpisode: nil,
            episodes: [],
            boxSetItems: [later, earlier]
        )?.id == "earlier")
        #expect(DetailPlaybackPolicy.playTarget(
            item: boxSet,
            nextEpisode: nil,
            episodes: [],
            boxSetItems: []
        ) == nil)
    }

    @Test func appendingBoxSetPageMergesSortedPlayableItems() {
        let folder = boxItem(id: "folder", date: 3, folder: true)
        let first = boxItem(id: "first", date: 10)
        let second = boxItem(id: "second", date: 20)
        let third = boxItem(id: "third", date: 30)
        var playable = DetailPlaybackPolicy.appendingBoxSetPage(
            playable: [],
            page: [third, folder, first]
        )
        #expect(playable.compactMap(\.id) == ["first", "third"])
        playable = DetailPlaybackPolicy.appendingBoxSetPage(playable: playable, page: [second])
        #expect(playable.compactMap(\.id) == ["first", "second", "third"])
        #expect(DetailPlaybackPolicy.appendingBoxSetPage(playable: playable, page: [folder]) == playable)
    }

    @Test func nextBoxSetItemOrdersPlayableItemsAndSkipsFolders() {
        let folder = boxItem(id: "folder", date: 1, folder: true)
        let played = boxItem(id: "played", date: 10, played: true)
        let unplayed = boxItem(id: "unplayed", date: 30)
        #expect(DetailPlaybackPolicy.nextBoxSetItem(from: [folder, played, unplayed])?.id == "unplayed")
        #expect(DetailPlaybackPolicy.nextBoxSetItem(from: [folder]) == nil)
        #expect(DetailPlaybackPolicy.nextBoxSetItem(from: []) == nil)
    }

    @Test func nextBoxSetItemPrioritizesInProgressAndFallsBack() {
        let unplayed = boxItem(id: "unplayed", date: 10)
        let progressLater = boxItem(id: "progress-later", date: 30, progress: 100)
        let progressEarlier = boxItem(id: "progress-earlier", date: 20, progress: 50)
        #expect(DetailPlaybackPolicy.nextBoxSetItem(
            from: [unplayed, progressLater, progressEarlier]
        )?.id == "progress-earlier")

        let watched = boxItem(id: "watched", date: 5, played: true)
        #expect(DetailPlaybackPolicy.nextBoxSetItem(from: [unplayed, watched])?.id == "unplayed")
        #expect(DetailPlaybackPolicy.nextBoxSetItem(from: [watched])?.id == "watched")
    }

    @Test func playActionTitleUsesResumeOnlyForProgress() {
        #expect(DetailPlaybackPolicy.playActionTitle(for: nil) == DetailStrings.play)
        #expect(DetailPlaybackPolicy.playActionTitle(
            for: BaseItemDto(id: "movie", name: "Movie", type: .movie)
        ) == DetailStrings.play)
        #expect(DetailPlaybackPolicy.playActionTitle(
            for: episode(id: "progress", progress: 100)
        ) == DetailStrings.resume)
        #expect(DetailPlaybackPolicy.playActionTitle(
            for: episode(id: "played", played: true, progress: 100)
        ) == DetailStrings.play)
    }

    @Test func playLabelAddsEpisodeForSeriesAndSeason() {
        let series = BaseItemDto(id: "series", name: "Series", type: .series)
        let season = BaseItemDto(id: "season", name: "Season", type: .season)
        let target = episode(id: "episode", progress: 100)
        let label = "\(DetailStrings.resume) \(DetailStrings.seasonEpisode(1, 2))"
        #expect(DetailPlaybackPolicy.playLabel(for: series, target: target) == label)
        #expect(DetailPlaybackPolicy.playLabel(for: season, target: target) == label)

        let movie = BaseItemDto(id: "movie", name: "Movie", type: .movie)
        #expect(DetailPlaybackPolicy.playLabel(for: movie, target: target) == DetailStrings.resume)
        #expect(DetailPlaybackPolicy.playLabel(for: series, target: nil) == DetailStrings.play)
        let unnumbered = BaseItemDto(id: "episode", name: "Episode", type: .episode)
        #expect(DetailPlaybackPolicy.playLabel(for: series, target: unnumbered) == DetailStrings.play)
    }

    @Test func isFavoriteUsesRootAndOverrides() {
        let root = BaseItemDto(id: "root", name: "Root", type: .series)
        let target = BaseItemDto(
            id: "target",
            name: "Target",
            type: .movie,
            userData: UserItemDataDto(isFavorite: true, key: "target")
        )
        #expect(DetailPlaybackPolicy.isFavorite(
            target: target, rootItem: root, rootIsFavorite: false, overrides: [:]
        ))
        #expect(!DetailPlaybackPolicy.isFavorite(
            target: target, rootItem: root, rootIsFavorite: false, overrides: ["target": false]
        ))
        #expect(DetailPlaybackPolicy.isFavorite(
            target: target, rootItem: root, rootIsFavorite: false, overrides: ["target": true]
        ))
        #expect(DetailPlaybackPolicy.isFavorite(
            target: root, rootItem: root, rootIsFavorite: true, overrides: ["root": false]
        ))
        #expect(!DetailPlaybackPolicy.isFavorite(
            target: root, rootItem: root, rootIsFavorite: false, overrides: [:]
        ))
        #expect(!DetailPlaybackPolicy.isFavorite(
            target: BaseItemDto(id: "plain", type: .movie),
            rootItem: root,
            rootIsFavorite: true,
            overrides: [:]
        ))
        #expect(!DetailPlaybackPolicy.isFavorite(
            target: BaseItemDto(type: .movie),
            rootItem: root,
            rootIsFavorite: true,
            overrides: [:]
        ))
    }

    private func episode(
        id: String,
        played: Bool = false,
        progress: Int = 0
    ) -> BaseItemDto {
        BaseItemDto(
            id: id,
            indexNumber: 2,
            name: "Episode \(id)",
            parentIndexNumber: 1,
            type: .episode,
            userData: UserItemDataDto(isPlayed: played, key: id, playbackPositionTicks: progress)
        )
    }

    private func boxItem(
        id: String,
        date: TimeInterval?,
        played: Bool = false,
        progress: Int = 0,
        folder: Bool = false
    ) -> BaseItemDto {
        var item = BaseItemDto(
            id: id,
            name: id,
            type: .movie,
            userData: UserItemDataDto(isPlayed: played, key: id, playbackPositionTicks: progress)
        )
        item.premiereDate = date.map(Date.init(timeIntervalSince1970:))
        item.isFolder = folder
        return item
    }
}
