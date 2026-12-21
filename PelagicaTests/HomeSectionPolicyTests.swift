import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Home section policy")
struct HomeSectionPolicyTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    @Test func contentSectionsExcludeTheMediaBarAndKeepOrder() {
        let sections = HomeSectionPolicy.contentSections
        #expect(sections.count == 2)
        guard case .continueWatching = sections[0] else {
            Issue.record("Expected Continue Watching first")
            return
        }
        guard case .libraryRows = sections[1] else {
            Issue.record("Expected library rows second")
            return
        }
    }

    @Test func continueLimitUsesFirstValidContinueSectionOrDefault() {
        #expect(HomeSectionPolicy.continueLimit(in: HomeLayout.sections) == 20)
        #expect(HomeSectionPolicy.continueLimit(in: [.libraryRows]) == 20)
        let custom = HomeScreenSection.continueWatching(ContinueWatchingSection(limit: 7))
        let zero = HomeScreenSection.continueWatching(ContinueWatchingSection(limit: 0))
        #expect(HomeSectionPolicy.continueLimit(in: [.libraryRows, custom]) == 7)
        #expect(HomeSectionPolicy.continueLimit(in: [.continueWatching(ContinueWatchingSection(limit: nil))]) == 20)
        #expect(HomeSectionPolicy.continueLimit(in: [zero]) == 20)
    }

    @Test func onlyContinueWatchingRefreshesProgress() {
        let sections = HomeSectionPolicy.contentSections
        #expect(HomeSectionPolicy.showsProgress(sections[0]))
        #expect(!HomeSectionPolicy.showsProgress(sections[1]))
        #expect(!HomeSectionPolicy.showsProgress(.mediaBar(MediaBarSection(showFavoriteButton: true))))
    }

    @Test func rowKindsMatchSectionType() {
        let continueSection = HomeScreenSection.continueWatching(ContinueWatchingSection(
            titleLine: .parentTitle,
            detailLine: [.progressPercentage],
            limit: 5
        ))
        let continueKind = HomeSectionPolicy.rowKind(for: continueSection, calendar: utcCalendar)
        guard case .continueStyle(let titleLine, let detailLines) = continueKind else {
            Issue.record("Expected continue style")
            return
        }
        #expect(titleLine == .parentTitle)
        #expect(detailLines == [.progressPercentage])

        let posterKind = HomeSectionPolicy.rowKind(for: .libraryRows, calendar: utcCalendar)
        guard case .poster = posterKind else {
            Issue.record("Expected poster style")
            return
        }
        #expect(HomeSectionPolicy.rowKind(
            for: .mediaBar(MediaBarSection()),
            calendar: utcCalendar
        ) == nil)
    }

    @Test func loadingSlotsUseSectionDefaults() {
        let custom = HomeScreenSection.continueWatching(ContinueWatchingSection(title: ""))
        let slots = HomeSectionPolicy.loadingSlots(for: [custom, .libraryRows])
        #expect(slots.count == 2)
        #expect(slots[0].skeletonKind == .landscape)
        #expect(slots[0].title == Strings.Home.continueWatching)
        #expect(slots[1].skeletonKind == .poster)
        #expect(slots[1].title == nil)
        #expect(slots[0].id != slots[1].id)
    }

    @Test func mediaBarSelectionReturnsFirstMediaBar() {
        #expect(HomeSectionPolicy.mediaBarSection(in: HomeSectionPolicy.contentSections) == nil)
        let section = HomeSectionPolicy.mediaBarSection(in: HomeLayout.sections)
        #expect(section != nil)
        #expect(section?.showFavoriteButton == true)
    }

    @Test func continueLimitDefaultsForEmptyAndInvalidSections() {
        #expect(HomeSectionPolicy.continueLimit(in: []) == 20)
        let custom = HomeScreenSection.continueWatching(ContinueWatchingSection(limit: 7))
        let zero = HomeScreenSection.continueWatching(ContinueWatchingSection(limit: 0))
        let negative = HomeScreenSection.continueWatching(ContinueWatchingSection(limit: -3))
        #expect(HomeSectionPolicy.continueLimit(in: [zero, custom]) == 20)
        #expect(HomeSectionPolicy.continueLimit(in: [negative]) == 20)
    }

    @Test func loadingSlotsAndTitlesHandleEmptyAndNonContinueSections() {
        #expect(HomeSectionPolicy.loadingSlots(for: []).isEmpty)
        #expect(HomeSectionPolicy.placeholderTitle(for: .mediaBar(MediaBarSection())) == nil)
        #expect(HomeSectionPolicy.placeholderTitle(for: .libraryRows) == nil)
        #expect(HomeSectionPolicy.skeletonKind(for: .mediaBar(MediaBarSection())) == .poster)
        #expect(HomeSectionPolicy.skeletonKind(for: .libraryRows) == .poster)
        #expect(HomeSectionPolicy.continueWatchingTitle(for: .libraryRows) == Strings.Home.continueWatching)

        let custom = HomeScreenSection.continueWatching(ContinueWatchingSection(title: "Recent"))
        let empty = HomeScreenSection.continueWatching(ContinueWatchingSection(title: ""))
        #expect(HomeSectionPolicy.continueWatchingTitle(for: custom) == "Recent")
        #expect(HomeSectionPolicy.continueWatchingTitle(for: empty) == Strings.Home.continueWatching)
    }

    @Test func mediaBarSelectionUsesFirstMatchAndEmptyInput() {
        let first = MediaBarSection(showFavoriteButton: true)
        let second = MediaBarSection(showFavoriteButton: false)
        let sections: [HomeScreenSection] = [.libraryRows, .mediaBar(first), .mediaBar(second)]
        #expect(HomeSectionPolicy.mediaBarSection(in: []) == nil)
        #expect(HomeSectionPolicy.mediaBarSection(in: sections)?.showFavoriteButton == true)
    }

    @Test func continueRowKindKeepsNilOptions() {
        let section = HomeScreenSection.continueWatching(ContinueWatchingSection())
        let kind = HomeSectionPolicy.rowKind(for: section, calendar: utcCalendar)
        guard case .continueStyle(let titleLine, let detailLines) = kind else {
            Issue.record("Expected continue style")
            return
        }
        #expect(titleLine == nil)
        #expect(detailLines == nil)
    }

    @Test func libraryItemTypesCoverHomeLibraries() {
        #expect(HomeSectionPolicy.libraryItemTypes[.movies] == [.movie])
        #expect(HomeSectionPolicy.libraryItemTypes[.tvshows] == [.series])
        #expect(HomeSectionPolicy.libraryItemTypes[.boxsets] == [.boxSet])
        #expect(HomeSectionPolicy.supportedLibraryCollectionTypes == [.movies, .tvshows, .boxsets])
        #expect(HomeSectionPolicy.continueWatchingTitle(for: .libraryRows) == Strings.Home.continueWatching)
    }
}
