import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct PlaybackProgressTests {
    @Test func testProgressFraction() {
        let item = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 250)
        )
        #expect(item.playbackProgress == 0.25)
    }

    @Test func testProgressClampsToRange() {
        let over = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 2000)
        )
        #expect(over.playbackProgress == 1)
    }

    @Test func testProgressIsNilWithoutPositionOrRuntime() {
        let noPosition = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item")
        )
        #expect(noPosition.playbackProgress == nil)
        let noRuntime = BaseItemDto(
            runTimeTicks: 0,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 1)
        )
        #expect(noRuntime.playbackProgress == nil)
        let zeroPosition = BaseItemDto(
            runTimeTicks: 1000,
            userData: UserItemDataDto(key: "item", playbackPositionTicks: 0)
        )
        #expect(zeroPosition.playbackProgress == nil)
    }
}
