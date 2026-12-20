import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct SubtitleStyleStoreTests {
    @Test func testInitialStyleIsDefault() {
        let store = SubtitleStyleStore()
        #expect(store.style == SubtitleStyle.default)
    }

    @Test func testUpdateChangesStyle() {
        let store = SubtitleStyleStore()
        store.update { $0.textSize = .large }
        #expect(store.style.textSize == .large)
        store.update { $0.font = .serif }
        #expect(store.style.textSize == .large)
        #expect(store.style.font == .serif)
    }

    @Test func testResetRestoresDefault() {
        let store = SubtitleStyleStore()
        store.update { $0.textSize = .extraLarge }
        #expect(store.style != SubtitleStyle.default)
        store.reset()
        #expect(store.style == SubtitleStyle.default)
    }

    @Test func testLoadWithoutUserKeepsStyle() async throws {
        let store = SubtitleStyleStore()
        store.update { $0.textSize = .small }
        let client = JellyfinClient(configuration: .init(
            url: try #require(URL(string: "https://example.test")),
            accessToken: "token",
            client: "Pelagica tvOS",
            deviceName: "Apple TV",
            deviceID: "test-device",
            version: "1.0"
        ))
        await store.load(client: client, userID: nil)
        #expect(store.style.textSize == .small)
    }
}
