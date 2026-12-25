import Foundation
import IdentifiedCollections
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Home row transforms")
struct HomeRowsTransformTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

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
        let rows = HomeSnapshotRows.snapshot(
            snapshot,
            sections: HomeSectionPolicy.contentSections,
            calendar: utcCalendar
        )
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
        let rows = HomeSnapshotRows.snapshot(
            snapshot,
            sections: HomeSectionPolicy.contentSections,
            calendar: utcCalendar
        )

        #expect(rows[0]?.first?.items.first?.id == "movie-1")
        #expect(rows[1]?.first?.title == "Films")
        #expect(rows[1]?.first?.libraryID == "lib-1")
        #expect(rows[1]?.first?.collectionType == .movies)
    }

    @Test func mergeHandlesEmptyInputsAndDuplicateNewRows() {
        let empty = HomeRowMerge.merge(existing: [], newRows: [])
        #expect(empty.isEmpty)

        let first = row(title: "First", ids: ["first"])
        let second = row(title: "Second", ids: ["second"])
        let appended = HomeRowMerge.merge(existing: [], newRows: [first, second])
        #expect(appended.map(\.title) == ["First", "Second"])

        let cleared = HomeRowMerge.merge(existing: appended, newRows: [])
        #expect(cleared.isEmpty)

        let duplicate = HomeRowMerge.merge(
            existing: appended,
            newRows: [row(title: "First", ids: ["replacement"]), row(title: "First", ids: ["final"])]
        )
        #expect(duplicate.map(\.title) == ["First"])
        #expect(duplicate.first?.items.first?.id == "final")
    }

    @Test func mergeReportsShelfContentChanges() {
        let first = row(title: "First", ids: ["first"])
        let existing = IdentifiedArray(uniqueElements: [first])
        #expect(!HomeRowMerge.mergeResult(existing: existing, newRows: [first]).shelfChanged)

        let changed = HomeRowMerge.mergeResult(
            existing: existing,
            newRows: [row(title: "First", ids: ["replacement"])]
        )
        #expect(changed.shelfChanged)

        var mirrorMovie = BaseItemDto(id: "first", type: .movie)
        mirrorMovie.overview = "Mirror only"
        let mirrorRow = HomeRow(
            title: "First",
            items: [mirrorMovie],
            kind: .poster(detailText: { _ in "" })
        )
        let liveRow = row(title: "First", ids: ["first"])
        #expect(!HomeRowMerge.mergeResult(
            existing: IdentifiedArray(uniqueElements: [mirrorRow]),
            newRows: [liveRow]
        ).shelfChanged)
    }

    @Test @MainActor func rowSnappingTargetsUniformRows() {
        let snapping = RowSnapping()
        snapping.rowCount = 4
        snapping.offset = 0
        #expect(snapping.target(toward: 120, viewportHeight: 100) == 100)

        snapping.offset = 100
        #expect(snapping.target(toward: 20, viewportHeight: 100) == 0)
    }

    @Test func rowIdentityAndEmptyStateUseStableFields() {
        let row = HomeRow(
            title: "Continue Watching",
            items: [],
            kind: .poster(detailText: { _ in "" })
        )
        #expect(row.id == "row-Continue Watching")
        #expect(row.isEmpty)
        let populated = self.row(title: "Populated", ids: ["movie-1"])
        #expect(!populated.isEmpty)
    }

    @Test func snapshotIgnoresEmptySectionsAndMediaBar() {
        let snapshot = MirrorHomeSnapshot(continueWatching: [], libraryRows: [])
        let rows = HomeSnapshotRows.snapshot(
            snapshot,
            sections: [.mediaBar(MediaBarSection()), .libraryRows],
            calendar: utcCalendar
        )
        #expect(rows[0] == nil)
        #expect(rows[1]?.isEmpty == true)
        #expect(HomeSnapshotRows.snapshot(
            snapshot,
            sections: [],
            calendar: utcCalendar
        ).isEmpty)
    }

    @Test func snapshotPreservesLibraryRowOrder() {
        let firstView = MirrorView(
            id: "lib-1",
            name: "Films",
            collectionType: CollectionType.movies.rawValue,
            itemType: nil,
            sortIndex: 0
        )
        let secondView = MirrorView(
            id: "lib-2",
            name: "Shows",
            collectionType: CollectionType.tvshows.rawValue,
            itemType: nil,
            sortIndex: 1
        )
        let snapshot = MirrorHomeSnapshot(
            continueWatching: [],
            libraryRows: [
                MirrorLibraryRow(view: firstView, items: []),
                MirrorLibraryRow(view: secondView, items: [])
            ]
        )
        let rows = HomeSnapshotRows.snapshot(
            snapshot,
            sections: [.libraryRows],
            calendar: utcCalendar
        )
        #expect(rows[0]?.map(\.title) == ["Films", "Shows"])
        #expect(rows[0]?.map(\.libraryID) == ["lib-1", "lib-2"])
    }

    @Test func cachedRowsHandleEmptyAndInvalidSections() {
        #expect(HomeSnapshotRows.cached(
            [],
            sections: HomeSectionPolicy.contentSections,
            calendar: utcCalendar
        ).isEmpty)
        let cached = [
            CachedHomeRow(
                index: -1,
                title: "Negative",
                items: [],
                libraryID: nil,
                collectionType: nil
            ),
            CachedHomeRow(
                index: 0,
                title: "Media Bar",
                items: [],
                libraryID: nil,
                collectionType: nil
            ),
            CachedHomeRow(
                index: 2,
                title: "Out of range",
                items: [],
                libraryID: nil,
                collectionType: nil
            )
        ]
        let sections: [HomeScreenSection] = [.mediaBar(MediaBarSection()), .libraryRows]
        let rows = HomeSnapshotRows.cached(cached, sections: sections, calendar: utcCalendar)
        #expect(rows.isEmpty)

        let valid = CachedHomeRow(
            index: 1,
            title: "Films",
            items: [BaseItemDto(id: "movie-1", type: .movie)],
            libraryID: "lib-1",
            collectionType: .movies
        )
        let mapped = HomeSnapshotRows.cached(
            [valid, valid],
            sections: sections,
            calendar: utcCalendar
        )
        #expect(mapped[1]?.map(\.title) == ["Films", "Films"])
        #expect(mapped[1]?.first?.libraryID == "lib-1")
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
        let rows = HomeSnapshotRows.cached(
            cached,
            sections: HomeSectionPolicy.contentSections,
            calendar: utcCalendar
        )
        #expect(rows[0]?.first?.title == "Continue")
        #expect(rows[99] == nil)
    }
}
