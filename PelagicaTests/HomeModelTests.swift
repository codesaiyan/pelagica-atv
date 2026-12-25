import Clocks
import Foundation
import IdentifiedCollections
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct HomeModelTests {
    private func row(title: String, items: [BaseItemDto] = [], libraryID: String? = nil) -> HomeRow {
        HomeRow(
            title: title,
            items: items,
            kind: .poster(detailText: { _ in "" }),
            libraryID: libraryID,
            collectionType: nil
        )
    }

    @Test func testMergeRowsUpdatesAddsAndRemoves() {
        let model = HomeModel()
        let first = row(title: "First", items: [BaseItemDto(id: "first")])
        let second = row(title: "Second", items: [BaseItemDto(id: "second")])
        model.slots = [HomeSlot(rows: IdentifiedArray(uniqueElements: [first, second]), isLoading: true)]

        let updated = row(title: "Second", items: [BaseItemDto(id: "new")])
        let third = row(title: "Third", items: [BaseItemDto(id: "third")])
        model.mergeRows(into: 0, rows: [updated, third])

        #expect(model.slots[0].rows.map(\.title) == ["Second", "Third"])
        #expect(model.slots[0].rows[id: "row-Second"]?.items.first?.id == "new")
        #expect(!model.slots[0].isLoading)
        #expect(model.rows.map(\.title) == ["Second", "Third"])
        #expect(model.rows[id: "row-Second"]?.items.first?.id == "new")
        model.mergeRows(into: 5, rows: [first])
        #expect(model.slots.count == 1)
    }

    @Test func testSnapshotIgnoresSectionsPastTheSlotCount() {
        let model = HomeModel()
        model.slots = [HomeSlot()]
        let movie = BaseItemDto(id: "movie-1", type: .movie)
        let snapshot = MirrorHomeSnapshot(continueWatching: [movie], libraryRows: [])

        model.applyMirrorSnapshot(snapshot, sections: HomeSectionPolicy.contentSections)

        #expect(model.slots.count == 1)
        #expect(model.slots[0].rows.first?.items.first?.id == "movie-1")
        #expect(!model.slots[0].isLoading)
    }

    @Test func testEmptySnapshotClearsLibraryRows() {
        let model = HomeModel()
        model.slots = HomeSectionPolicy.loadingSlots(for: HomeSectionPolicy.contentSections)
        model.mergeRows(into: 1, rows: [row(title: "Old", items: [BaseItemDto(id: "old")], libraryID: "lib-old")])
        let snapshot = MirrorHomeSnapshot(continueWatching: [], libraryRows: [])

        model.applyMirrorSnapshot(snapshot, sections: HomeSectionPolicy.contentSections)

        #expect(model.slots[1].rows.isEmpty)
        #expect(!model.slots[1].isLoading)
        #expect(model.rows.isEmpty)
    }

    @Test func testApplyMirrorSnapshotFillsContentSlots() {
        let model = HomeModel()
        model.slots = HomeSectionPolicy.loadingSlots(for: HomeSectionPolicy.contentSections)
        let movie = BaseItemDto(id: "movie-1", name: "Movie", type: .movie)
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

        model.applyMirrorSnapshot(snapshot, sections: HomeSectionPolicy.contentSections)

        #expect(model.slots[0].rows.count == 1)
        #expect(model.slots[0].rows.first?.items.first?.id == "movie-1")
        #expect(!model.slots[0].isLoading)
        #expect(model.slots[1].rows.count == 1)
        #expect(model.slots[1].rows.first?.title == "Films")
        #expect(model.slots[1].rows.first?.libraryID == "lib-1")
        #expect(model.slots[1].rows.first?.collectionType == .movies)
        #expect(!model.slots[1].isLoading)
        #expect(model.rows.map(\.id) == ["row-Continue Watching", "library-lib-1"])
    }

    @Test func testApplyContinueWatchingLeavesOtherSlots() {
        let model = HomeModel()
        model.slots = HomeSectionPolicy.loadingSlots(for: HomeSectionPolicy.contentSections)
        model.slots[1] = HomeSlot(
            rows: IdentifiedArray(uniqueElements: [row(title: "Manual", libraryID: "lib-x")]),
            isLoading: false
        )
        let snapshot = MirrorHomeSnapshot(
            continueWatching: [BaseItemDto(id: "movie-2", name: "Movie 2", type: .movie)],
            libraryRows: []
        )

        model.applyContinueWatching(snapshot, sections: HomeSectionPolicy.contentSections)

        #expect(model.slots[0].rows.first?.items.first?.id == "movie-2")
        #expect(model.slots[1].rows.map(\.title) == ["Manual"])
    }

    @Test func testConfigureMediaBarFromSections() {
        let model = HomeModel()
        #expect(model.configureMediaBar(from: HomeSectionPolicy.contentSections) == nil)
        #expect(!model.hasMediaBarSection)
        #expect(!model.mediaBarShowFavoriteButton)

        let section = model.configureMediaBar(from: HomeLayout.sections)
        #expect(section != nil)
        #expect(model.hasMediaBarSection)
        #expect(model.mediaBarShowFavoriteButton)
    }

    @Test func testContentSectionsAndDefaults() {
        #expect(HomeSectionPolicy.contentSections.count == 2)
        #expect(HomeSectionPolicy.continueLimit(in: HomeLayout.sections) == 20)
        #expect(HomeSectionPolicy.showsProgress(HomeSectionPolicy.contentSections[0]))
        #expect(!HomeSectionPolicy.showsProgress(HomeSectionPolicy.contentSections[1]))
        #expect((nil as Int?).orDefaultLimit(20) == 20)
        #expect(Optional(0).orDefaultLimit(20) == 20)
        #expect(Optional(-3).orDefaultLimit(20) == 20)
        #expect(Optional(5).orDefaultLimit(20) == 5)
        #expect((nil as String?).orDefault("fallback") == "fallback")
        #expect(Optional("").orDefault("fallback") == "fallback")
        #expect(Optional("title").orDefault("fallback") == "title")
    }

    @Test func testHeroSlidesSkipContinueWatchingAndRefreshAfterRowsChange() {
        let model = HomeModel()
        let continueRow = HomeRow(
            title: "Continue",
            items: [BaseItemDto(id: "cw", type: .movie)],
            kind: .continueStyle(titleLine: nil, detailLines: nil)
        )
        model.slots = [HomeSlot(rows: IdentifiedArray(uniqueElements: [continueRow]), isLoading: false)]
        model.mediaBarItems = [
            BaseItemDto(id: "cw", type: .movie),
            BaseItemDto(id: "hero", type: .movie)
        ]
        #expect(model.heroSlides().compactMap(\.id) == ["hero"])

        model.mergeRows(into: 0, rows: [HomeRow(
            title: "Continue",
            items: [BaseItemDto(id: "other", type: .movie)],
            kind: .continueStyle(titleLine: nil, detailLines: nil)
        )])
        #expect(model.heroSlides().compactMap(\.id) == ["cw", "hero"])

        model.mediaBarItems = []
        #expect(model.heroSlides().isEmpty)
    }

    @Test func testMirrorRefreshDebouncesWithTestClock() async {
        let clock = TestClock()
        let model = HomeModel(clock: clock)
        model.scheduleMirrorRefresh()
        await clock.advance(by: .milliseconds(100))
        model.scheduleMirrorRefresh()
        await clock.advance(by: .milliseconds(100))
        await Task.yield()
        #expect(model.mirrorRefreshGeneration == 0)
        await clock.advance(by: .milliseconds(50))
        #expect(await eventually { model.mirrorRefreshGeneration == 1 })
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }

    @Test func testLoadHomeWithoutAppState() async {
        let model = HomeModel()
        await model.loadHome()
        #expect(!model.isLoadingConfig)
        #expect(!model.hasLoaded)
        #expect(model.slots.isEmpty)

        let applied = await model.applyMirrorHome(HomeSectionPolicy.contentSections)
        #expect(!applied)
        await model.mirrorDidUpdate()
        await model.refreshProgressRows()
        await model.applyCachedShelf(HomeSectionPolicy.contentSections)
        model.saveShelf(HomeSectionPolicy.contentSections)
        #expect(model.slots.isEmpty)
    }
}
