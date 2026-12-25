import Clocks
import JellyfinAPI
import Testing
@testable import Pelagica

struct HomeFocusLogicTests {
    @Test func testDownFromHeroEntersRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: true,
            canExitRows: false,
            blockedDirection: nil
        )
        #expect(
            state.decision(
                fromHero: true,
                fromRows: false,
                heading: .down,
                nextInHero: false,
                nextInRows: false
            )
            == .handoff(rowsActive: true)
        )
    }

    @Test func testDownFromHeroDoesNothingWithoutRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: false,
            canExitRows: false,
            blockedDirection: nil
        )
        #expect(
            state.decision(
                fromHero: true,
                fromRows: false,
                heading: .down,
                nextInHero: false,
                nextInRows: false
            )
            == .allow
        )
    }

    @Test func testUpFromFirstRowReturnsToHero() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: nil
        )
        #expect(
            state.decision(
                fromHero: false,
                fromRows: true,
                heading: .upward,
                nextInHero: false,
                nextInRows: false
            )
            == .handoff(rowsActive: false)
        )
    }

    @Test func testUpFromLowerRowStaysInRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: false,
            blockedDirection: nil
        )
        #expect(
            state.decision(
                fromHero: false,
                fromRows: true,
                heading: .upward,
                nextInHero: false,
                nextInRows: false
            )
            == .allow
        )
    }

    @Test func testBlockedHeadingRejectsRepeatedSwipeMove() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: .upward
        )
        #expect(
            state.decision(
                fromHero: false,
                fromRows: true,
                heading: .upward,
                nextInHero: false,
                nextInRows: false
            )
            == .block
        )
    }

    @Test func testBlockedHeadingOverridesHandoffAndAllowsOtherMoves() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: .down
        )
        #expect(
            state.decision(
                fromHero: true,
                fromRows: false,
                heading: .down,
                nextInHero: false,
                nextInRows: false
            )
            == .block
        )
        #expect(
            state.decision(
                fromHero: true,
                fromRows: false,
                heading: .right,
                nextInHero: false,
                nextInRows: false
            )
            == .allow
        )
    }

    @Test func testBoundaryPressFromFirstRowReturnsToHero() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: nil
        )
        #expect(
            HomeFocusBoundaryLogic.boundaryHandoff(
                state: state,
                focusedInHero: false,
                focusedInRows: true,
                heading: .upward
            )
            == false
        )
    }

    @Test func testBoundaryPressFromHeroEntersRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: true,
            canExitRows: false,
            blockedDirection: nil
        )
        #expect(
            HomeFocusBoundaryLogic.boundaryHandoff(
                state: state,
                focusedInHero: true,
                focusedInRows: false,
                heading: .down
            )
            == true
        )
    }

    @Test func testBoundaryHandoffReturnsNilForBlockedOrNonBoundaryInputs() {
        let blocked = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: .down
        )
        #expect(HomeFocusBoundaryLogic.boundaryHandoff(
            state: blocked,
            focusedInHero: true,
            focusedInRows: false,
            heading: .down
        ) == nil)

        let cannotEnter = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: false,
            canExitRows: true,
            blockedDirection: nil
        )
        #expect(HomeFocusBoundaryLogic.boundaryHandoff(
            state: cannotEnter,
            focusedInHero: true,
            focusedInRows: false,
            heading: .down
        ) == nil)
        #expect(HomeFocusBoundaryLogic.boundaryHandoff(
            state: cannotEnter,
            focusedInHero: true,
            focusedInRows: false,
            heading: .right
        ) == nil)
    }

    @Test func testStageVisibilityShowsHeroWhenHeroActive() {
        let visibility = HomeStageVisibility.forRowsActive(false)
        #expect(visibility.heroAlpha == 1)
        #expect(visibility.showcaseAlpha == 0)
        #expect(visibility.heroInteractive)
        #expect(!visibility.rowsInteractive)
    }

    @Test func testStageVisibilityShowsShowcaseWhenRowsActive() {
        let visibility = HomeStageVisibility.forRowsActive(true)
        #expect(visibility.heroAlpha == 0)
        #expect(visibility.showcaseAlpha == 1)
        #expect(!visibility.heroInteractive)
        #expect(visibility.rowsInteractive)
    }

    @Test func testNextShowcaseSlideWrapsAndHandlesSingleSlide() {
        let first = BaseItemDto(id: "first", type: .movie)
        let second = BaseItemDto(id: "second", type: .movie)
        #expect(HomeShowcaseNavigation.nextSlide(in: [first, second], after: 0)?.id == "second")
        #expect(HomeShowcaseNavigation.nextSlide(in: [first, second], after: 1)?.id == "first")
        #expect(HomeShowcaseNavigation.nextSlide(in: [first], after: 0) == nil)
        #expect(HomeShowcaseNavigation.nextSlide(in: [], after: 0) == nil)
        #expect(HomeShowcaseNavigation.nextSlide(in: [first, second], after: 5)?.id == "second")
    }
}

@MainActor
struct HomeFocusModelTests {
    @Test func focusDebouncesWithTestClock() async {
        let clock = TestClock()
        let model = HomeFocusModel(clock: clock)
        let first = BaseItemDto(id: "first", type: .movie)
        let second = BaseItemDto(id: "second", type: .movie)
        model.focus(first)
        await clock.advance(by: .milliseconds(100))
        model.focus(second)
        await clock.advance(by: .milliseconds(100))
        #expect(model.focusedItem == nil)
        await clock.advance(by: .milliseconds(50))
        #expect(model.focusedItem?.id == "second")
        #expect(model.cardFocusCount == 2)
    }
}
