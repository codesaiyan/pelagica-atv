import CoreGraphics
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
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

    @Test func homeScrollHintOnlyShowsInShowcaseWithRows() {
        #expect(ScrollHintPolicy.isHomeHintVisible(
            isShowcase: true, hasCurrentSlide: true, hasRows: true))
        #expect(!ScrollHintPolicy.isHomeHintVisible(
            isShowcase: false, hasCurrentSlide: true, hasRows: true))
        #expect(!ScrollHintPolicy.isHomeHintVisible(
            isShowcase: true, hasCurrentSlide: false, hasRows: true))
        #expect(!ScrollHintPolicy.isHomeHintVisible(
            isShowcase: true, hasCurrentSlide: true, hasRows: false))
    }

    @Test func playerTrackLabelsUseFallbacks() {
        let audio = MediaStream(index: 3, type: .audio)
        #expect(PlayerTrackLabels.audioTitle(for: audio) == "\(Strings.Item.audio) 3")
        let subtitle = MediaStream(index: 4, language: "eng", type: .subtitle)
        #expect(!PlayerTrackLabels.subtitleTitle(for: subtitle).isEmpty)
        let fallbackSubtitle = MediaStream(index: 5, type: .subtitle)
        #expect(PlayerTrackLabels.subtitleTitle(for: fallbackSubtitle) == "\(Strings.Item.subtitle) 5")
    }

    @Test func seasonTitleFallsBackToNumberThenGenericTitle() {
        let named = BaseItemDto(id: "s1", name: "Season One", type: .season)
        #expect(DetailLabels.seasonTitle(for: named) == "Season One")
        let numbered = BaseItemDto(id: "s2", indexNumber: 2, type: .season)
        #expect(DetailLabels.seasonTitle(for: numbered) == "\(DetailStrings.seasonTitle) 2")
        let generic = BaseItemDto(id: "s3", type: .season)
        #expect(DetailLabels.seasonTitle(for: generic) == DetailStrings.seasonTitle)
    }
}
