import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct AppStateTests {
    @Test func testInitialStateAndIdentity() {
        let state = AppState()
        #expect(!state.isLoggedIn)
        state.profiles = []
        state.isAddingProfile = false
        #expect(!state.showsProfilePicker)
        #expect(state.clientName == "Pelagica tvOS")
        #expect(state.deviceName == "Apple TV")
        let firstID = state.deviceID
        #expect(!firstID.isEmpty)
        #expect(state.deviceID == firstID)
    }

    @Test func testMakeConfiguration() throws {
        let state = AppState()
        let url = try #require(URL(string: "https://example.test"))
        let configuration = state.makeConfiguration(url: url, accessToken: "token-1")
        #expect(configuration.url == url)
        #expect(configuration.accessToken == "token-1")
        #expect(configuration.client == state.clientName)
        #expect(configuration.deviceName == state.deviceName)
        #expect(configuration.deviceID == state.deviceID)
    }

    @Test func testIsLoggedInRequiresClientAndUser() throws {
        let state = AppState()
        let url = try #require(URL(string: "https://example.test"))
        state.client = state.makeClient(url: url, accessToken: "token-1")
        #expect(!state.isLoggedIn)
        state.currentUser = UserDto(id: "user-1", name: "User")
        #expect(state.isLoggedIn)
    }

    @Test func testNotifyWatchStateChanged() {
        let state = AppState()
        let initial = state.watchStateVersion
        state.notifyWatchStateChanged()
        #expect(state.watchStateVersion == initial + 1)
        state.notifyWatchStateChanged()
        #expect(state.watchStateVersion == initial + 2)
        state.notifyFavoriteChanged()
        #expect(state.watchStateVersion == initial + 3)
    }

    @Test func testResolveServerRejectsBlankInput() async {
        let state = AppState()
        do {
            _ = try await state.resolveServer(fromInput: "   ")
            Issue.record("Expected invalidAddress error")
        } catch {
            #expect(error is ConnectionError)
        }
    }

    @Test func testAuthorizeQuickConnectWithoutClientIsFalse() async throws {
        let state = AppState()
        let authorized = try await state.authorizeQuickConnect(code: "code")
        #expect(!authorized)
    }
}
