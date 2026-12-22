import Clocks
import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
@Suite("Remote control service")
struct RemoteControlServiceTests {
    @Test func userDataBurstWaitsOnClockAndKeepsLatest() async throws {
        let clock = TestClock()
        let service = RemoteControlService(clock: clock)
        var received: [[UserItemDataDto]] = []
        service.onUserDataChanged = { received.append($0) }

        service.receiveUserDataChanges([
            UserItemDataDto(key: "item-1", playbackPositionTicks: 100)
        ])
        try? await Task.sleep(for: .milliseconds(20))
        await clock.advance(by: .milliseconds(999))
        await Task.yield()
        #expect(received.isEmpty)

        service.receiveUserDataChanges([
            UserItemDataDto(key: "item-1", playbackPositionTicks: 200),
            UserItemDataDto(key: "item-2", playbackPositionTicks: 50)
        ])
        try? await Task.sleep(for: .milliseconds(20))
        await clock.advance(by: .milliseconds(999))
        await Task.yield()
        #expect(received.isEmpty)

        await clock.advance(by: .milliseconds(1))
        await Task.yield()
        #expect(received.count == 1)
        let updates = try #require(received.first)
        #expect(updates.count == 2)
        let item1 = try #require(updates.first { ($0.itemID ?? $0.key) == "item-1" })
        let item2 = try #require(updates.first { ($0.itemID ?? $0.key) == "item-2" })
        #expect(item1.playbackPositionTicks == 200)
        #expect(item2.playbackPositionTicks == 50)

        await clock.advance(by: .milliseconds(1_000))
        await Task.yield()
        #expect(received.count == 1)
    }
}
