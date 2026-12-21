import Testing
@testable import Pelagica

struct HomeRowMoveLogicTests {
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

    @Test func testRowMoveLogicHandlesEmptyRowsAndSideways() {
        #expect(HomeRowMoveLogic.decision(from: 0, direction: .upward, rowCount: 0) == .handoffToStage)
        #expect(HomeRowMoveLogic.decision(from: 0, direction: .down, rowCount: 0) == .block)
        #expect(HomeRowMoveLogic.decision(from: 0, direction: .left, rowCount: 3) == .block)
        #expect(HomeRowMoveLogic.decision(from: 0, direction: .right, rowCount: 3) == .block)
        #expect(HomeRowMoveLogic.decision(from: 1, direction: .upward, rowCount: 1) == .move(toRow: 0))
    }

    @Test func testNearestItemIndexHandlesEmptyAndInvalidGeometry() {
        let empty = HomeRowMoveGeometry(
            windowMidX: 450,
            targetFrameMinX: 0,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 200,
            spacing: 24,
            itemCount: 0
        )
        #expect(HomeRowMoveLogic.nearestItemIndex(empty) == 0)

        let zeroStride = HomeRowMoveGeometry(
            windowMidX: 450,
            targetFrameMinX: 0,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 0,
            spacing: 0,
            itemCount: 4
        )
        #expect(HomeRowMoveLogic.nearestItemIndex(zeroStride) == 0)

        let beforeStart = HomeRowMoveGeometry(
            windowMidX: 0,
            targetFrameMinX: 500,
            contentOffsetX: 0,
            horizontalInset: 64,
            itemWidth: 200,
            spacing: 24,
            itemCount: 4
        )
        #expect(HomeRowMoveLogic.nearestItemIndex(beforeStart) == 0)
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
