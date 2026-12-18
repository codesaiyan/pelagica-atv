import XCTest
@testable import Pelagica

@MainActor
final class HomeFocusLogicTests: XCTestCase {
    func testDownFromHeroEntersRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: true,
            canExitRows: false,
            blockedDirection: nil
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.decision(
                state: state,
                fromHero: true,
                fromRows: false,
                heading: .down,
                nextInHero: false,
                nextInRows: false
            ),
            .handoff(rowsActive: true)
        )
    }

    func testDownFromHeroDoesNothingWithoutRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: false,
            canExitRows: false,
            blockedDirection: nil
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.decision(
                state: state,
                fromHero: true,
                fromRows: false,
                heading: .down,
                nextInHero: false,
                nextInRows: false
            ),
            .allow
        )
    }

    func testUpFromFirstRowReturnsToHero() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: nil
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.decision(
                state: state,
                fromHero: false,
                fromRows: true,
                heading: .up,
                nextInHero: false,
                nextInRows: false
            ),
            .handoff(rowsActive: false)
        )
    }

    func testUpFromLowerRowStaysInRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: false,
            blockedDirection: nil
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.decision(
                state: state,
                fromHero: false,
                fromRows: true,
                heading: .up,
                nextInHero: false,
                nextInRows: false
            ),
            .allow
        )
    }

    func testBlockedHeadingRejectsRepeatedSwipeMove() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: .up
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.decision(
                state: state,
                fromHero: false,
                fromRows: true,
                heading: .up,
                nextInHero: false,
                nextInRows: false
            ),
            .block
        )
    }

    func testBoundaryPressFromFirstRowReturnsToHero() {
        let state = HomeFocusBoundaryState(
            rowsActive: true,
            canEnterRows: true,
            canExitRows: true,
            blockedDirection: nil
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.boundaryHandoff(
                state: state,
                focusedInHero: false,
                focusedInRows: true,
                heading: .up
            ),
            false
        )
    }

    func testBoundaryPressFromHeroEntersRows() {
        let state = HomeFocusBoundaryState(
            rowsActive: false,
            canEnterRows: true,
            canExitRows: false,
            blockedDirection: nil
        )
        XCTAssertEqual(
            HomeFocusBoundaryLogic.boundaryHandoff(
                state: state,
                focusedInHero: true,
                focusedInRows: false,
                heading: .down
            ),
            true
        )
    }

    func testStageVisibilityShowsHeroWhenHeroActive() {
        let visibility = HomeStageVisibility.forRowsActive(false)
        XCTAssertEqual(visibility.heroAlpha, 1)
        XCTAssertEqual(visibility.showcaseAlpha, 0)
        XCTAssertTrue(visibility.heroInteractive)
        XCTAssertFalse(visibility.rowsInteractive)
    }

    func testStageVisibilityShowsShowcaseWhenRowsActive() {
        let visibility = HomeStageVisibility.forRowsActive(true)
        XCTAssertEqual(visibility.heroAlpha, 0)
        XCTAssertEqual(visibility.showcaseAlpha, 1)
        XCTAssertFalse(visibility.heroInteractive)
        XCTAssertTrue(visibility.rowsInteractive)
    }

    func testRowMoveUpFromFirstRowHandsOffToStage() {
        XCTAssertEqual(
            HomeRowMoveLogic.decision(from: 0, direction: .up, rowCount: 3),
            .handoffToStage
        )
    }

    func testRowMoveUpFromLowerRowTargetsPreviousRow() {
        XCTAssertEqual(
            HomeRowMoveLogic.decision(from: 2, direction: .up, rowCount: 3),
            .move(toRow: 1)
        )
    }

    func testRowMoveDownTargetsNextRow() {
        XCTAssertEqual(
            HomeRowMoveLogic.decision(from: 0, direction: .down, rowCount: 3),
            .move(toRow: 1)
        )
    }

    func testRowMoveDownFromLastRowBlocks() {
        XCTAssertEqual(
            HomeRowMoveLogic.decision(from: 2, direction: .down, rowCount: 3),
            .block
        )
    }

    func testNearestItemIndexKeepsColumn() {
        let index = HomeRowMoveLogic.nearestItemIndex(
            windowMidX: 450,
            targetFrameMinX: 0,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 200,
            spacing: 24,
            itemCount: 5
        )
        XCTAssertEqual(index, 1)
    }

    func testNearestItemIndexClampsToLastItem() {
        let index = HomeRowMoveLogic.nearestItemIndex(
            windowMidX: 4000,
            targetFrameMinX: 0,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 200,
            spacing: 24,
            itemCount: 3
        )
        XCTAssertEqual(index, 2)
    }
}
