import Foundation
import IdentifiedCollections
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Home row transforms")
struct HomeRowsTransformTests {
    private func row(title: String, ids: [String] = []) -> HomeRow {
        HomeRow(
            title: title,
            items: ids.map { BaseItemDto(id: $0, type: .movie) },
            kind: .poster(detailText: { _ in "" })
        )
    }

    @Test func mergeUpdatesAppendsAndRemovesRows() {
        let first = row(title: "First", ids: ["old"])
        let second = row(title: "Second", ids: ["second"])
        let existing = IdentifiedArray(uniqueElements: [first, second])
        let merged = HomeRowMerge.merge(
            existing: existing,
            newRows: [row(title: "Second", ids: ["new"]), row(title: "Third", ids: ["third"])]
        )

        #expect(merged.map(\.title) == ["Second", "Third"])
        #expect(merged[id: "row-Second"]?.items.first?.id == "new")
    }

    @Test func rowIdentityIsStableForLibrariesAndTitles() {
        let library = HomeRow(
            title: "Films",
            items: [],
            kind: .poster(detailText: { _ in "" }),
            libraryID: "lib-1"
        )
        let titled = row(title: "Continue Watching")
        #expect(library.id == "library-lib-1")
        #expect(titled.id == "row-Continue Watching")
        #expect(library.id == HomeRow(
            title: "Renamed",
            items: [],
            kind: .poster(detailText: { _ in "" }),
            libraryID: "lib-1"
        ).id)
    }

    @Test func snapshotWithEmptyLibraryStillClearsTheSlot() {
        let snapshot = MirrorHomeSnapshot(continueWatching: [], libraryRows: [])
        let rows = HomeSnapshotRows.snapshot(snapshot, sections: HomeSectionPolicy.contentSections)
        #expect(rows[1]?.isEmpty == true)
    }

    @Test func snapshotMapsContinueWatchingAndLibraryRows() {
        var movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
        movie.premiereDate = Date(timeIntervalSince1970: 1_577_836_800)
        let view = MirrorView(
            id: "lib-1",
            name: "Films",
            collectionType: CollectionType.movies.rawValue,
            itemType: nil,
            sortIndex: 0
        )
        let snapshot = MirrorHomeSnapshot(
            continueWatching: [movie],
            libraryRows: [MirrorLibraryRow(view: view, items: [movie])]
        )
        let rows = HomeSnapshotRows.snapshot(snapshot, sections: HomeSectionPolicy.contentSections)

        #expect(rows[0]?.first?.items.first?.id == "movie-1")
        #expect(rows[1]?.first?.title == "Films")
        #expect(rows[1]?.first?.libraryID == "lib-1")
        #expect(rows[1]?.first?.collectionType == .movies)
    }

    @Test func cachedRowsSkipSectionsWithoutARowKind() {
        let cached = [
            CachedHomeRow(
                index: 0,
                title: "Continue",
                items: [BaseItemDto(id: "movie-1", type: .movie)],
                libraryID: nil,
                collectionType: nil
            ),
            CachedHomeRow(
                index: 99,
                title: "Out of range",
                items: [],
                libraryID: nil,
                collectionType: nil
            )
        ]
        let rows = HomeSnapshotRows.cached(cached, sections: HomeSectionPolicy.contentSections)
        #expect(rows[0]?.first?.title == "Continue")
        #expect(rows[99] == nil)
    }
}
