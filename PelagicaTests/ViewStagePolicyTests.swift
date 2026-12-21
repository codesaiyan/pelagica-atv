import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("View stage and label policy")
struct ViewStagePolicyTests {
    @Test func playerStageChoosesFailureThenControlsThenLoading() {
        #expect(VideoPlayerStage.stage(didFailToResolve: true, isLoaded: true) == .failed)
        #expect(VideoPlayerStage.stage(didFailToResolve: true, isLoaded: false) == .failed)
        #expect(VideoPlayerStage.stage(didFailToResolve: false, isLoaded: true) == .controls)
        #expect(VideoPlayerStage.stage(didFailToResolve: false, isLoaded: false) == .loading)
    }

    @Test func homeContentStageMatchesViewConditions() {
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: true,
            hasRows: true,
            hasSlides: true,
            hasCurrentSlide: true,
            hasBrowsingItem: true
        ) == .loading)
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: true,
            hasSlides: false,
            hasCurrentSlide: false,
            hasBrowsingItem: true
        ) == .rows)
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: true,
            hasSlides: true,
            hasCurrentSlide: true,
            hasBrowsingItem: false
        ) == .hero)
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: true,
            hasSlides: true,
            hasCurrentSlide: false,
            hasBrowsingItem: true
        ) == .hero)
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: false,
            hasSlides: false,
            hasCurrentSlide: false,
            hasBrowsingItem: false
        ) == .empty)
    }

    @Test func homeContentStageGivesRowsPrecedenceAndEmptyFallback() {
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: true,
            hasSlides: false,
            hasCurrentSlide: true,
            hasBrowsingItem: true
        ) == .rows)
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: true,
            hasSlides: true,
            hasCurrentSlide: false,
            hasBrowsingItem: false
        ) == .empty)
        #expect(HomeStageVisibility.contentStage(
            isLoadingConfig: false,
            hasRows: false,
            hasSlides: true,
            hasCurrentSlide: true,
            hasBrowsingItem: false
        ) == .hero)
    }

    @Test func playerTrackLabelsUseFallbacks() {
        let audio = MediaStream(index: 3, type: .audio)
        #expect(PlayerTrackLabels.audioTitle(for: audio) == "\(Strings.Item.audio) 3")
        let noIndexAudio = MediaStream(type: .audio)
        #expect(PlayerTrackLabels.audioTitle(for: noIndexAudio) == "\(Strings.Item.audio) 0")
        let subtitle = MediaStream(index: 4, language: "eng", type: .subtitle)
        #expect(PlayerTrackLabels.subtitleTitle(for: subtitle) == "eng")
        let fallbackSubtitle = MediaStream(index: 5, type: .subtitle)
        #expect(PlayerTrackLabels.subtitleTitle(for: fallbackSubtitle) == "\(Strings.Item.subtitle) 5")
    }

    @Test func playerTrackLabelsPreferDisplayTitleOverLanguage() {
        var audio = MediaStream(index: 1, language: "eng", type: .audio)
        audio.displayTitle = "English 5.1"
        #expect(PlayerTrackLabels.audioTitle(for: audio) == "English 5.1")

        var subtitle = MediaStream(index: 2, language: "fra", type: .subtitle)
        subtitle.displayTitle = "French"
        #expect(PlayerTrackLabels.subtitleTitle(for: subtitle) == "French")

        let languageOnly = MediaStream(index: 3, language: "jpn", type: .audio)
        #expect(PlayerTrackLabels.audioTitle(for: languageOnly) == "jpn")
    }

    @Test func seasonTitleFallsBackToNumberThenGenericTitle() {
        let named = BaseItemDto(id: "s1", name: "Season One", type: .season)
        #expect(DetailLabels.seasonTitle(for: named) == "Season One")
        let numbered = BaseItemDto(id: "s2", indexNumber: 2, type: .season)
        #expect(DetailLabels.seasonTitle(for: numbered) == "\(DetailStrings.seasonTitle) 2")
        let generic = BaseItemDto(id: "s3", type: .season)
        #expect(DetailLabels.seasonTitle(for: generic) == DetailStrings.seasonTitle)
    }

    @Test func seasonTitleTreatsEmptyNameAsMissing() {
        let emptyName = BaseItemDto(id: "s1", indexNumber: 1, name: "", type: .season)
        #expect(DetailLabels.seasonTitle(for: emptyName) == "\(DetailStrings.seasonTitle) 1")
        let emptyNameNoIndex = BaseItemDto(id: "s2", name: "", type: .season)
        #expect(DetailLabels.seasonTitle(for: emptyNameNoIndex) == DetailStrings.seasonTitle)
        let zeroIndex = BaseItemDto(id: "s3", indexNumber: 0, type: .season)
        #expect(DetailLabels.seasonTitle(for: zeroIndex) == "\(DetailStrings.seasonTitle) 0")
    }
}
