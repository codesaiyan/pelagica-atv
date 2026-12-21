import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

struct MirrorLibraryPagePlanTests {
    private func query(
        scope: MirrorLibraryPageQuery.Scope,
        watchFilter: MirrorWatchFilter = .all,
        locationTypes: [String]? = nil,
        cursorSortName: String? = nil,
        cursorID: String? = nil,
        limit: Int = 48
    ) -> MirrorLibraryPageQuery {
        MirrorLibraryPageQuery(
            scope: scope,
            watchFilter: watchFilter,
            locationTypes: locationTypes,
            cursorSortName: cursorSortName,
            cursorID: cursorID,
            limit: limit
        )
    }

    @Test func movieLibraryAllFilterPlansSQLAndBindings() {
        let plan = MirrorLibraryPagePlan.make(
            query: query(scope: .library(id: "lib-1", collectionType: "movies")),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(plan?.whereClause == "WHERE library_id = ? AND item_type IN (?)")
        #expect(plan?.bindings == ["lib-1", "Movie"])
        #expect(plan?.isTVShowsInProgress == false)
        #expect(plan?.sql.hasSuffix("ORDER BY sort_name COLLATE NOCASE ASC, id ASC LIMIT ?") == true)
    }

    @Test func watchFiltersForLibraryAndFavorites() {
        let unwatched = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                watchFilter: .unwatched
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(unwatched?.whereClause.contains("played = 0") == true)

        let watched = MirrorLibraryPagePlan.make(
            query: query(scope: .favorites(type: "Movie"), watchFilter: .watched),
            librarySynced: false,
            favoritesSynced: true,
            detailSynced: false,
            fullSynced: false
        )
        #expect(watched?.whereClause == "WHERE is_favorite = 1 AND item_type = ? AND played = 1")
        #expect(watched?.bindings == ["Movie"])

        let progress = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                watchFilter: .inProgress
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(progress?.whereClause.contains("played = 0 AND playback_position_ticks > 0") == true)
    }

    @Test func tvInProgressRequiresDetailOrFullSync() {
        let tvQuery = query(
            scope: .library(id: "tv-1", collectionType: "tvshows"),
            watchFilter: .inProgress
        )
        let cold = MirrorLibraryPagePlan.make(
            query: tvQuery,
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(cold == nil)

        let detail = MirrorLibraryPagePlan.make(
            query: tvQuery,
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: true,
            fullSynced: false
        )
        #expect(detail?.isTVShowsInProgress == true)
        #expect(detail?.whereClause.contains("EXISTS (SELECT 1 FROM items ep") == true)
        #expect(detail?.bindings == ["tv-1", "Series"])

        let warm = MirrorLibraryPagePlan.make(
            query: tvQuery,
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: true
        )
        #expect(warm != nil)
    }

    @Test func scopeSyncFlagsAndUnsupportedCollections() {
        let unsyncedLibrary = MirrorLibraryPagePlan.make(
            query: query(scope: .library(id: "lib-1", collectionType: "movies")),
            librarySynced: false,
            favoritesSynced: true,
            detailSynced: true,
            fullSynced: true
        )
        #expect(unsyncedLibrary == nil)

        let unsyncedFavorites = MirrorLibraryPagePlan.make(
            query: query(scope: .favorites(type: "Movie")),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: true,
            fullSynced: true
        )
        #expect(unsyncedFavorites == nil)

        for collection in [nil, "books", "music"] {
            let plan = MirrorLibraryPagePlan.make(
                query: query(scope: .library(id: "lib-1", collectionType: collection)),
                librarySynced: true,
                favoritesSynced: true,
                detailSynced: true,
                fullSynced: true
            )
            #expect(plan == nil)
        }
    }

    @Test func locationAndCursorFilters() {
        let filtered = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                locationTypes: [LocationType.fileSystem.rawValue],
                cursorSortName: "Alien",
                cursorID: "movie-2"
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(filtered?.bindings == ["lib-1", "Movie", "FileSystem", "Alien", "Alien", "movie-2"])
        #expect(filtered?.whereClause.contains("location_type = ?") == true)
        #expect(filtered?.whereClause.contains("sort_name COLLATE NOCASE > ? COLLATE NOCASE") == true)

        let rejectedLocation = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                locationTypes: [LocationType.fileSystem.rawValue, "Offline"]
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(rejectedLocation == nil)

        let partialCursor = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                cursorSortName: "Alien"
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(partialCursor?.bindings == ["lib-1", "Movie"])
        #expect(partialCursor?.whereClause.contains("sort_name") == false)
    }
}
