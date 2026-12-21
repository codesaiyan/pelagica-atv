import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Mirror library plan edge cases")
struct MirrorLibraryPagePlanEdgeTests {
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

    @Test func favoritesApplyEveryWatchFilter() {
        let all = MirrorLibraryPagePlan.make(
            query: query(scope: .favorites(type: "Movie")),
            librarySynced: false,
            favoritesSynced: true,
            detailSynced: false,
            fullSynced: false
        )
        #expect(all?.whereClause == "WHERE is_favorite = 1 AND item_type = ?")
        #expect(all?.bindings == ["Movie"])
        #expect(all?.isTVShowsInProgress == false)

        let unwatched = MirrorLibraryPagePlan.make(
            query: query(scope: .favorites(type: "Movie"), watchFilter: .unwatched),
            librarySynced: false,
            favoritesSynced: true,
            detailSynced: false,
            fullSynced: false
        )
        #expect(unwatched?.whereClause == "WHERE is_favorite = 1 AND item_type = ? AND played = 0")

        let inProgress = MirrorLibraryPagePlan.make(
            query: query(scope: .favorites(type: "Series"), watchFilter: .inProgress),
            librarySynced: false,
            favoritesSynced: true,
            detailSynced: false,
            fullSynced: false
        )
        #expect(inProgress?.whereClause.contains("played = 0 AND playback_position_ticks > 0") == true)
        #expect(inProgress?.isTVShowsInProgress == false)
    }

    @Test func tvNonProgressDoesNotRequireDetailSync() {
        for watchFilter in [MirrorWatchFilter.all, .unwatched, .watched] {
            let plan = MirrorLibraryPagePlan.make(
                query: query(
                    scope: .library(id: "tv-1", collectionType: "tvshows"),
                    watchFilter: watchFilter
                ),
                librarySynced: true,
                favoritesSynced: false,
                detailSynced: false,
                fullSynced: false
            )
            #expect(plan != nil)
            #expect(plan?.isTVShowsInProgress == false)
            #expect(plan?.bindings == ["tv-1", "Series"])
        }
        let unsyncedTV = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "tv-1", collectionType: "tvshows"),
                watchFilter: .inProgress
            ),
            librarySynced: false,
            favoritesSynced: true,
            detailSynced: true,
            fullSynced: true
        )
        #expect(unsyncedTV == nil)
    }

    @Test func emptyAndDuplicateLocationTypesAddOneFilesystemFilter() {
        let empty = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                locationTypes: []
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(empty?.whereClause.contains("location_type = ?") == true)
        #expect(empty?.bindings.contains("FileSystem") == true)

        let duplicate = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                locationTypes: ["FileSystem", "FileSystem"]
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(duplicate?.whereClause.components(separatedBy: "location_type = ?").count == 2)
        #expect(duplicate?.bindings.filter { $0 == "FileSystem" }.count == 1)
    }

    @Test func partialCursorRequiresBothNameAndID() {
        let idOnly = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                cursorID: "movie-2"
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(idOnly?.whereClause.contains("sort_name") == false)
        #expect(idOnly?.bindings == ["lib-1", "Movie"])

        let nameOnly = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                cursorSortName: "Alien"
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(nameOnly?.bindings == ["lib-1", "Movie"])
    }

    @Test func invalidCollectionStringsAndSyncFlagsReturnNil() {
        for collection in ["", "Movies", "TVShows"] {
            let plan = MirrorLibraryPagePlan.make(
                query: query(scope: .library(id: "lib-1", collectionType: collection)),
                librarySynced: true,
                favoritesSynced: true,
                detailSynced: true,
                fullSynced: true
            )
            #expect(plan == nil)
        }
        let unsyncedFavorites = MirrorLibraryPagePlan.make(
            query: query(scope: .favorites(type: "Movie")),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: true,
            fullSynced: true
        )
        #expect(unsyncedFavorites == nil)
    }

    @Test func planSQLKeepsOrderAndLimitPlaceholder() {
        let plan = MirrorLibraryPagePlan.make(
            query: query(
                scope: .library(id: "lib-1", collectionType: "movies"),
                watchFilter: .unwatched,
                locationTypes: ["FileSystem"],
                cursorSortName: "Alien",
                cursorID: "movie-2",
                limit: 25
            ),
            librarySynced: true,
            favoritesSynced: false,
            detailSynced: false,
            fullSynced: false
        )
        #expect(plan?.sql.contains(MirrorSQL.itemSelect) == true)
        #expect(plan?.sql.hasSuffix("ORDER BY sort_name COLLATE NOCASE ASC, id ASC LIMIT ?") == true)
        #expect(plan?.bindings == ["lib-1", "Movie", "FileSystem", "Alien", "Alien", "movie-2"])
    }
}
