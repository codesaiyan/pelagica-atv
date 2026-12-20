import Testing
@testable import Pelagica

@MainActor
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

    @Test func testRowMoveUpFromFirstRowHandsOffToStage() {
        #expect(
            HomeRowMoveLogic.decision(from: 0, direction: .upward, rowCount: 3)
                == .handoffToStage
        )
    }

    @Test func testRowMoveUpFromLowerRowTargetsPreviousRow() {
        #expect(
            HomeRowMoveLogic.decision(from: 2, direction: .upward, rowCount: 3)
                == .move(toRow: 1)
        )
    }

    @Test func testRowMoveDownTargetsNextRow() {
        #expect(
            HomeRowMoveLogic.decision(from: 0, direction: .down, rowCount: 3)
                == .move(toRow: 1)
        )
    }

    @Test func testRowMoveDownFromLastRowBlocks() {
        #expect(
            HomeRowMoveLogic.decision(from: 2, direction: .down, rowCount: 3)
                == .block
        )
    }

    @Test func testNearestItemIndexKeepsColumn() {
        let index = HomeRowMoveLogic.nearestItemIndex(HomeRowMoveGeometry(
            windowMidX: 450,
            targetFrameMinX: 0,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 200,
            spacing: 24,
            itemCount: 5
        ))
        #expect(index == 1)
    }

    @Test func testNearestItemIndexClampsToLastItem() {
        let index = HomeRowMoveLogic.nearestItemIndex(HomeRowMoveGeometry(
            windowMidX: 4000,
            targetFrameMinX: 0,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 200,
            spacing: 24,
            itemCount: 3
        ))
        #expect(index == 2)
    }
}
