//
//  AppState.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

@MainActor
@Observable
final class AppState {
    var client: JellyfinClient?
    var currentUser: UserDto?

    /// The signed-in user, fetched once and kept. A caller that needs the user's settings asks for
    /// this instead of sending `getCurrentUser` again.
    @discardableResult
    func ensureCurrentUser(client: JellyfinClient) async -> UserDto? {
        if let currentUser { return currentUser }
        guard let user = try? await client.send(Paths.getCurrentUser).value else { return nil }
        currentUser = user
        return user
    }
    var serverName: String?
    var isRestoringSession = true
    var profiles: IdentifiedArrayOf<Profile> = []
    var activeProfile: Profile?
    var isAddingProfile = false
    var reauthServer: DiscoveredServer?
    var watchStateVersion = 0

    var cachedUserViews: [BaseItemDto]?

    /// One request per session: libraries change only when the server changes.
    func userViews(client wantedClient: JellyfinClient) async -> [BaseItemDto]? {
        if let cachedUserViews { return cachedUserViews }
        guard let userID = currentUser?.id else { return nil }
        // `includeExternalContent` carries the user's external libraries (plugin and
        // virtual folders), such as "Movies For You". Without it the server hides them.
        guard let views = try? await wantedClient.send(Paths.userViews(userID: userID, parameters: .init(
            isIncludeExternalContent: true,
            isIncludeHidden: true
        ))).value.items else { return nil }
        cachedUserViews = views
        return views
    }

    let remoteControl = RemoteControlService()
    let mirror = MirrorCoordinator()
    /// Test seam: lets tests swap in a URL mock session.
    @ObservationIgnored var clientSessionConfiguration: URLSessionConfiguration = HTTPCaching.sessionConfiguration

    let keychain = KeychainStore()
    let defaults = UserDefaults.standard
    let playbackPreferences = PlaybackPreferences()

    enum DefaultsKey {
        static let profiles = "pelagica.profiles"
        static let deviceID = "pelagica.deviceID"

        // Single Session storage from before profiles existed. Only read for migration
        static let legacyServerURL = "pelagica.serverURL"
        static let legacyServerName = "pelagica.serverName"
    }

    init() {
        if let data = defaults.data(forKey: DefaultsKey.profiles),
           let saved = try? JSONDecoder().decode([Profile].self, from: data) {
            profiles = IdentifiedArray(deduplicating: saved)
        }
        mirror.isPlaying = { [weak self] in self?.remoteControl.isPlaying == true }
        mirror.isSocketConnected = { [weak self] in self?.remoteControl.isConnected == true }
    }

    func notifyWatchStateChanged() {
        watchStateVersion += 1
        mirror.requestNextUpRefresh()
    }

    /// Favorite changes do not change Resume or Next Up ordering.
    func notifyFavoriteChanged() {
        watchStateVersion += 1
    }

    var isLoggedIn: Bool {
        client?.accessToken != nil && currentUser != nil
    }

    var showsProfilePicker: Bool {
        !isLoggedIn && !profiles.isEmpty && !isAddingProfile
    }

    var deviceID: String {
        if let existing = defaults.string(forKey: DefaultsKey.deviceID) {
            return existing
        }
        let generated = UUID().uuidString
        defaults.set(generated, forKey: DefaultsKey.deviceID)
        return generated
    }

    var deviceName: String {
        "Apple TV"
    }

    var clientName: String {
        "Pelagica tvOS"
    }

    /// Every client shares one cached session, so a repeated screen revalidates instead of
    /// downloading its answer again.
    func makeClient(url: URL, accessToken: String? = nil) -> JellyfinClient {
        JellyfinClient(
            configuration: makeConfiguration(url: url, accessToken: accessToken),
            sessionConfiguration: clientSessionConfiguration
        )
    }

    func makeConfiguration(url: URL, accessToken: String? = nil) -> JellyfinClient.Configuration {
        .init(
            url: url,
            accessToken: accessToken,
            client: clientName,
            deviceName: deviceName,
            deviceID: deviceID,
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        )
    }

    /// Normalizes user input into a server URL and confirms it's reachable.
    func resolveServer(fromInput input: String) async throws -> DiscoveredServer {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ConnectionError.invalidAddress }

        if trimmed.contains("://") {
            guard let url = URL(string: trimmed), url.host != nil else {
                throw ConnectionError.invalidAddress
            }
            return try await fetchServerInfo(url: url)
        }

        guard let httpsURL = URL(string: "https://\(trimmed)"), httpsURL.host != nil,
              let httpURL = URL(string: "http://\(trimmed)") else {
            throw ConnectionError.invalidAddress
        }

        return try await withThrowingTaskGroup(of: DiscoveredServer.self) { group in
            for url in [httpsURL, httpURL] {
                group.addTask {
                    do {
                        return try await self.fetchServerInfo(url: url)
                    } catch {
                        print("Pelagica connect: \(url.absoluteString) failed: \(error)")
                        throw error
                    }
                }
            }

            var lastError: Error = ConnectionError.invalidAddress
            while true {
                do {
                    guard let server = try await group.next() else { throw lastError }
                    group.cancelAll()
                    return server
                } catch {
                    lastError = error
                    if group.isEmpty { throw error }
                }
            }
        }
    }

    func fetchServerInfo(url: URL) async throws -> DiscoveredServer {
        let probeClient = makeClient(url: url)
        let info = try await probeClient.send(Paths.getPublicSystemInfo).value
        return DiscoveredServer(name: info.serverName ?? url.host ?? url.absoluteString, url: url)
    }

    func signIn(server: DiscoveredServer, username: String, password: String) async throws {
        let newClient = makeClient(url: server.url)
        let result = try await newClient.signIn(username: username, password: password)
        _ = try completeSignIn(client: newClient, result: result, server: server)
    }

    func initiateQuickConnect(server: DiscoveredServer) async throws -> QuickConnectInitResult? {
        let newClient = makeClient(url: server.url)
        let result = try await newClient.send(Paths.initiateQuickConnect).value
        guard let resultCode = result.code, let resultSecret = result.secret else { return nil }
        return QuickConnectInitResult(code: resultCode, secret: resultSecret)
    }

    func checkQuickConnectStatus(server: DiscoveredServer, secret: String) async throws -> Bool {
        let newClient = makeClient(url: server.url)
        let result = try await newClient.send(Paths.getQuickConnectState(secret: secret)).value
        guard let isAuthenticated = result.isAuthenticated else { return false }
        return isAuthenticated
    }

    func authenticateQuickConnect(server: DiscoveredServer, secret: String) async throws {
        let newClient = makeClient(url: server.url)
        let result = try await newClient.signIn(quickConnectSecret: secret)
        try completeSignIn(client: newClient, result: result, server: server)
    }

    /// Approves another device's pending Quick Connect request as the current user.
    func authorizeQuickConnect(code: String) async throws -> Bool {
        guard let client else { return false }
        let data = try await client.send(Paths.authorizeQuickConnect(code: code, userID: currentUser?.id)).value
        return String(bytes: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }

}
