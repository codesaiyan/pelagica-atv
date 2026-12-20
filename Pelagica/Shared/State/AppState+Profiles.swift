//
//  AppState+Profiles.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI

@MainActor
extension AppState {

    // MARK: - Profiles

    func profileImageURL(for profile: Profile) -> URL? {
        guard let tag = profile.imageTag else { return nil }
        let request = Paths.getUserImage(parameters: Paths.GetUserImageParameters(userID: profile.userID, tag: tag))
        return makeClient(url: profile.serverURL).url(with: request)
    }

    func restoreSession() async {
        defer { isRestoringSession = false }

        await migrateLegacySession()

        // With several profiles the user chooses; with exactly one we sign straight back in.
        if profiles.count == 1, let profile = profiles.first {
            try? await selectProfile(profile)
        }
    }

    /// Signs in with a profile's stored token. The saved profile and local mirror open at once;
    /// the server check runs in the background. If the token is missing or rejected, routes to
    /// the login flow for that profile's server instead.
    func selectProfile(_ profile: Profile) async throws {
        guard let token = keychain.readToken(forAccount: profile.id.uuidString) else {
            beginReauth(for: profile)
            return
        }

        let restoredClient = makeClient(url: profile.serverURL, accessToken: token)
        let savedUser = UserDto(
            id: profile.userID,
            name: profile.userName,
            primaryImageTag: profile.imageTag
        )
        activate(profile, client: restoredClient, user: savedUser)

        Task { [weak self] in
            await self?.refreshUserDetails(for: profile, client: restoredClient)
        }
    }

    /// Refreshes the user object without blocking startup or restarting the mirror.
    func refreshUserDetails(for profile: Profile, client restoredClient: JellyfinClient) async {
        do {
            let user = try await restoredClient.send(Paths.getCurrentUser).value
            guard activeProfile?.id == profile.id else { return }
            currentUser = user
            var updated = profile
            updated.userName = user.name ?? profile.userName
            updated.imageTag = user.primaryImageTag
            profiles.remove(id: updated.id)
            profiles.insert(updated, at: 0)
            activeProfile = updated
            persistProfiles()
        } catch {
            guard activeProfile?.id == profile.id else { return }
            guard isUnauthorized(error) else { return }
            keychain.deleteToken(forAccount: profile.id.uuidString)
            switchProfile()
            beginReauth(for: profile)
        }
    }

    func beginAddingProfile() {
        reauthServer = nil
        isAddingProfile = true
    }

    func cancelAddingProfile() {
        reauthServer = nil
        isAddingProfile = false
    }

    /// Leaves the current profile signed in on the server, and returns to the profile picker.
    func switchProfile() {
        mirror.stop()
        remoteControl.disconnect()
        client = nil
        currentUser = nil
        serverName = nil
        activeProfile = nil
        isAddingProfile = false
        reauthServer = nil
    }

    /// Signs the current profile out of its server and forgets it.
    func signOut() {
        guard let profile = activeProfile else { return }
        // The stored answers and rows carry this user's watched state, so they go with the sign-in.
        Task { await HTTPCaching.clearAll() }
        ShelfCache.clear()
        let signedOutClient = client
        switchProfile()
        mirror.delete(profileID: profile.id)
        forget(profile)

        Task {
            try? await signedOutClient?.signOut()
        }
    }

    /// Forgets a profile without needing it to be active. The server session is revoked best-effort.
    func removeProfile(_ profile: Profile) {
        let token = keychain.readToken(forAccount: profile.id.uuidString)
        mirror.delete(profileID: profile.id)
        forget(profile)

        guard let token else { return }
        let staleClient = makeClient(url: profile.serverURL, accessToken: token)
        Task {
            try? await staleClient.signOut()
        }
    }

    func forget(_ profile: Profile) {
        keychain.deleteToken(forAccount: profile.id.uuidString)
        profiles.remove(id: profile.id)
        persistProfiles()
    }

    func beginReauth(for profile: Profile) {
        reauthServer = profile.server
        isAddingProfile = true
    }

    func isUnauthorized(_ error: Error) -> Bool {
        if let apiError = error as? APIError, case .unacceptableStatusCode(401) = apiError {
            return true
        }
        return false
    }

    /// Saves (or refreshes) the profile for a completed sign-in and makes it the active one.
    @discardableResult
    func completeSignIn(
        client newClient: JellyfinClient,
        result: AuthenticationResult,
        server: DiscoveredServer
    ) throws -> Profile {
        guard let user = result.user, let userID = user.id, let token = result.accessToken else {
            throw ConnectionError.noAccessToken
        }

        let profile = profiles.first { $0.serverURL == server.url && $0.userID == userID }
            ?? Profile(
                id: UUID(),
                serverURL: server.url,
                serverName: server.name,
                userID: userID,
                userName: user.name ?? "Unknown"
            )

        keychain.saveToken(token, forAccount: profile.id.uuidString)
        activate(profile, client: newClient, user: user, serverName: server.name)
        return profile
    }

    /// Makes a profile current, refreshing its cached details from the server's view of the user.
    func activate(
        _ profile: Profile,
        client newClient: JellyfinClient,
        user: UserDto,
        serverName newServerName: String? = nil
    ) {
        var profile = profile
        profile.userName = user.name ?? profile.userName
        profile.imageTag = user.primaryImageTag
        if let newServerName { profile.serverName = newServerName }

        profiles.remove(id: profile.id)
        profiles.insert(profile, at: 0)
        persistProfiles()

        client = newClient
        currentUser = user
        cachedUserViews = nil
        serverName = profile.serverName
        activeProfile = profile
        isAddingProfile = false
        reauthServer = nil
        remoteControl.onUserDataChanged = { [weak self] updates in
            guard let self else { return }
            self.mirror.handleUserDataChanged(updates)
            self.notifyWatchStateChanged()
        }
        remoteControl.onLibraryChanged = { [weak self] info in
            self?.mirror.handleLibraryChanged(info)
        }
        remoteControl.onReconnect = { [weak self] in
            self?.mirror.handleReconnect()
        }
        remoteControl.connect(client: newClient, userID: profile.userID)
        mirror.start(profile: profile, client: newClient, user: user)
    }

    func persistProfiles() {
        defaults.set(try? JSONEncoder().encode(Array(profiles)), forKey: DefaultsKey.profiles)
    }

    /// Turns the pre-profiles single session (server URL in defaults, token keyed by URL) into a profile.
    func migrateLegacySession() async {
        guard let urlString = defaults.string(forKey: DefaultsKey.legacyServerURL) else { return }

        func clearLegacy() {
            keychain.deleteToken(forAccount: urlString)
            defaults.removeObject(forKey: DefaultsKey.legacyServerURL)
            defaults.removeObject(forKey: DefaultsKey.legacyServerName)
        }

        guard let url = URL(string: urlString), let token = keychain.readToken(forAccount: urlString) else {
            clearLegacy()
            return
        }

        let legacyClient = makeClient(url: url, accessToken: token)

        do {
            let user = try await legacyClient.send(Paths.getCurrentUser).value
            guard let userID = user.id else { return }

            let profile = Profile(
                id: UUID(),
                serverURL: url,
                serverName: defaults.string(forKey: DefaultsKey.legacyServerName) ?? url.host ?? urlString,
                userID: userID,
                userName: user.name ?? "Unknown",
                imageTag: user.primaryImageTag
            )
            keychain.saveToken(token, forAccount: profile.id.uuidString)
            profiles.append(profile)
            persistProfiles()
            clearLegacy()
        } catch {
            // Keep the legacy session for the next launch unless the server has rejected it.
            if isUnauthorized(error) { clearLegacy() }
        }
    }
}
