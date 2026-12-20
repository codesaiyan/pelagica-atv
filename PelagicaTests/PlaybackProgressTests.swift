import JellyfinAPI
import XCTest
@testable import Pelagica

@MainActor
final class PlaybackProgressTests: XCTestCase {
    func testProgressFraction() {
        let item = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 250)
        )
        XCTAssertEqual(item.playbackProgress, 0.25)
    }

    func testProgressClampsToRange() {
        let over = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 2000)
        )
        XCTAssertEqual(over.playbackProgress, 1)
    }

    func testProgressIsNilWithoutPositionOrRuntime() {
        let noPosition = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item")
        )
        XCTAssertNil(noPosition.playbackProgress)
        let noRuntime = BaseItemDto(
            runTimeTicks: 0,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 1)
        )
        XCTAssertNil(noRuntime.playbackProgress)
        let zeroPosition = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 0)
        )
        XCTAssertNil(zeroPosition.playbackProgress)
    }
}
