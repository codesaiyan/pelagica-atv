//
//  MirrorCoordinator.swift
//  Pelagica
//
//  Owns the active profile's mirror and background sync. View models read
//  local snapshots from here. Network fails fall back to nil.
//

import Combine
import Foundation
import Get
import JellyfinAPI

@MainActor
final class MirrorCoordinator: ObservableObject {
    @Published private(set) var revision = 0
    @Published private(set) var lastChange: MirrorChange?
    @Published private(set) var isSyncing = false
    @Published private(set) var lastError: String?

    /// Set by AppState. Low-priority sync waits while the player is open.
    var isPlaying: () -> Bool = { false }

    private var database: MirrorDatabase?
    private var activeProfile: Profile?
    private var activeClient: JellyfinClient?
    private var activeUser: UserDto?
    private var syncTask: Task<Void, Never>?
    private var nextUpTask: Task<Void, Never>?
    private var changeTask: Task<Void, Never>?
    private var coldContinuationTask: Task<Void, Never>?
    private var viewsRefreshTask: Task<Void, Never>?
    private var openWaiters: [CheckedContinuation<Void, Never>] = []

    private static let rowLimit = 10
    private static let continueLimit = 20
    private static let nextUpCooldown = Duration.milliseconds(1500)
    private static let coldSlicePause = Duration.seconds(10)

    // MARK: - Lifecycle

    func start(profile: Profile, client: JellyfinClient, user: UserDto) {
        stop()
        activeProfile = profile
        activeClient = client
        activeUser = user
        syncTask = Task { await openAndSync(profile: profile, client: client, user: user) }
    }

    /// Cancels the active sync and drops the current database handle.
    func stop() {
        syncTask?.cancel()
        syncTask = nil
        nextUpTask?.cancel()
        nextUpTask = nil
        changeTask?.cancel()
        changeTask = nil
        coldContinuationTask?.cancel()
        coldContinuationTask = nil
        viewsRefreshTask?.cancel()
        viewsRefreshTask = nil
        finishOpening()
        database = nil
        isSyncing = false
    }

    /// Removes one profile's mirror from disk, stopping it first if it is active.
    func delete(profileID: UUID) {
        if activeProfile?.id == profileID {
            stop()
            activeProfile = nil
            activeClient = nil
            activeUser = nil
        }
        Task.detached(priority: .utility) {
            MirrorDatabase.removeFiles(profileID: profileID)
        }
    }

    /// Clears every mirror and starts a fresh sync for the active profile.
    func clearCache() async {
        let profile = activeProfile
        let client = activeClient
        let user = activeUser
        stop()
        activeProfile = nil
        activeClient = nil
        activeUser = nil
        await Task.detached(priority: .utility) {
            MirrorDatabase.removeAllFiles()
        }.value
        if let profile, let client, let user {
            start(profile: profile, client: client, user: user)
        }
    }

    func diskUsage() async -> Int {
        await Task.detached(priority: .utility) {
            MirrorDatabase.diskUsage(profileID: nil)
        }.value
    }

    /// Refreshes views, progress rows, deltas and reconcile for the active profile.
    func refresh() {
        guard syncTask == nil || !isSyncing,
              let profile = activeProfile,
              let client = activeClient,
              let user = activeUser else { return }
        coldContinuationTask?.cancel()
        coldContinuationTask = nil
        syncTask?.cancel()
        syncTask = Task { await runSync(profile: profile, client: client, user: user) }
    }

    /// Refreshes Resume and Next Up after a watch-state change, with Jellybeam's 1.5 s cooldown.
    func requestNextUpRefresh() {
        nextUpTask?.cancel()
        guard activeProfile != nil else { return }
        nextUpTask = Task { [weak self] in
            try? await Task.sleep(for: Self.nextUpCooldown)
            guard !Task.isCancelled, let self else { return }
            await self.refreshProgressOnly()
        }
    }

    private func refreshProgressOnly() async {
        guard let database,
              let profile = activeProfile,
              let client = activeClient else { return }
        let engine = makeEngine(database: database, client: client, userID: profile.userID)
        await engine.refreshProgress()
    }

    // MARK: - Live changes

    /// Applies a WebSocket `LibraryChanged` event: fetch changed ids, remove deleted ids,
    /// refresh box-set membership, and move Next Up.
    func handleLibraryChanged(_ info: LibraryUpdateInfo) {
        let added = info.itemsAdded ?? []
        let updated = info.itemsUpdated ?? []
        let removed = info.itemsRemoved ?? []
        let foldersChanged = !(info.foldersAddedTo ?? []).isEmpty || !(info.foldersRemovedFrom ?? []).isEmpty
        guard foldersChanged || !added.isEmpty || !updated.isEmpty || !removed.isEmpty else { return }
        if foldersChanged {
            scheduleViewsRefresh()
        }
        guard !added.isEmpty || !updated.isEmpty || !removed.isEmpty else { return }
        Task { [weak self] in
            guard let self,
                  let database = self.database,
                  let profile = self.activeProfile,
                  let client = self.activeClient else { return }
            let engine = self.makeEngine(database: database, client: client, userID: profile.userID)
            await engine.applyLibraryChanged(added: added, updated: updated, removed: removed)
        }
    }

    /// Folder changes can add or remove a library. Re-read views after the batch settles.
    private func scheduleViewsRefresh() {
        guard viewsRefreshTask == nil else { return }
        viewsRefreshTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            defer { self.viewsRefreshTask = nil }
            while self.isSyncing {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
            }
            guard let database = self.database else { return }
            await database.clearMeta("last_views_sync")
            self.refresh()
        }
    }

    /// Applies a WebSocket `UserDataChanged` patch and refreshes Next Up for episodes.
    func handleUserDataChanged(_ updates: [UserItemDataDto]) {
        guard let database, !updates.isEmpty else { return }
        Task { [weak self] in
            let changed = await database.applyUserData(updates)
            guard let self, !changed.isEmpty else { return }
            if await database.hasEpisode(among: changed) {
                self.requestNextUpRefresh()
            }
        }
    }

    /// A reconnect may have missed events while offline; recheck views and run warm sync.
    func handleReconnect() {
        Task { [weak self] in
            guard let self, let database = self.database else { return }
            await database.clearMeta("last_views_sync")
            self.refresh()
        }
    }

    // MARK: - Sync

    private func makeEngine(database: MirrorDatabase, client: JellyfinClient, userID: String) -> MirrorSyncEngine {
        MirrorSyncEngine(
            database: database,
            client: client,
            userID: userID,
            isPlaying: { [weak self] in
                guard let self else { return false }
                return await self.isPlayingNow()
            },
            onNextUpRefresh: { [weak self] in
                await self?.requestNextUpRefresh()
            },
            onError: { [weak self] message in
                guard let self else { return }
                await self.setError(message)
            }
        )
    }

    private func openAndSync(profile: Profile, client: JellyfinClient, user: UserDto) async {
        isSyncing = true
        defer { isSyncing = false }
        let profileID = profile.id

        let opened: MirrorDatabase
        do {
            opened = try await Task.detached(priority: .utility) {
                try MirrorDatabase(profileID: profileID)
            }.value
        } catch {
            lastError = String(describing: error)
            finishOpening()
            return
        }
        guard !Task.isCancelled, activeProfile?.id == profileID else {
            finishOpening()
            return
        }
        database = opened
        finishOpening()
        startChangeListener(database: opened)
        bump(.views)
        await runSync(profile: profile, client: client, user: user)
    }

    private func startChangeListener(database: MirrorDatabase) {
        changeTask?.cancel()
        changeTask = Task { [weak self] in
            let stream = await database.changes()
            for await kind in stream {
                guard !Task.isCancelled else { break }
                self?.bump(kind)
            }
        }
    }

    private func runSync(profile: Profile, client: JellyfinClient, user: UserDto) async {
        guard let database else { return }
        isSyncing = true
        defer { isSyncing = false }
        lastError = nil
        let engine = makeEngine(database: database, client: client, userID: profile.userID)
        let hasMoreColdWork = await engine.runSync()
        guard !Task.isCancelled, hasMoreColdWork else { return }
        scheduleColdContinuation()
    }

    /// Runs the next cold slice later so a large library walk is spread over time.
    private func scheduleColdContinuation() {
        guard coldContinuationTask == nil else { return }
        coldContinuationTask = Task { [weak self] in
            try? await Task.sleep(for: Self.coldSlicePause)
            guard !Task.isCancelled, let self else { return }
            self.coldContinuationTask = nil
            self.refresh()
        }
    }

    private func isPlayingNow() -> Bool {
        isPlaying()
    }

    private func setError(_ message: String) {
        lastError = message
    }

    private func bump(_ kind: MirrorChange.Kind) {
        revision += 1
        lastChange = MirrorChange(kind: kind, revision: revision)
    }
}

@MainActor
extension MirrorCoordinator {

    // MARK: - Queries

    /// Waits for the local database open. It never waits for network sync.
    func waitForDatabase() async {
        if database != nil { return }
        await withCheckedContinuation { continuation in
            openWaiters.append(continuation)
        }
    }

    private func finishOpening() {
        let waiters = openWaiters
        openWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
    }

    func isReady() async -> Bool {
        guard let database else { return false }
        return await database.isReady()
    }

    func homeSnapshot(continueLimit: Int = 20, hiddenLibraryIDs: Set<String>? = nil) async -> MirrorHomeSnapshot? {
        guard let database else { return nil }
        let hidden = hiddenLibraryIDs ?? Set(activeUser?.configuration?.myMediaExcludes ?? [])
        return await database.homeSnapshot(continueLimit: continueLimit, hiddenLibraryIDs: hidden)
    }

    func libraryPage(_ query: MirrorLibraryPageQuery) async -> MirrorLibraryPage? {
        guard let database else { return nil }
        return await database.libraryPage(query)
    }

    func favorites(type: String, limit: Int) async -> [BaseItemDto]? {
        guard let database else { return nil }
        return await database.favorites(type: type, limit: limit)
    }

    func item(id: String) async -> BaseItemDto? {
        guard let database else { return nil }
        return await database.item(id: id)
    }

    func seasons(seriesID: String) async -> [BaseItemDto]? {
        guard let database else { return nil }
        return await database.seasons(seriesID: seriesID)
    }

    func episodes(seriesID: String, seasonID: String) async -> [BaseItemDto]? {
        guard let database else { return nil }
        return await database.episodes(seriesID: seriesID, seasonID: seasonID)
    }

    func nextEpisode(seriesID: String) async -> BaseItemDto? {
        guard let database else { return nil }
        return await database.nextEpisode(seriesID: seriesID)
    }

    func boxSetItems(boxSetID: String, offset: Int, limit: Int) async -> MirrorLibraryPage? {
        guard let database else { return nil }
        return await database.boxSetItems(boxSetID: boxSetID, offset: offset, limit: limit)
    }

    // MARK: - Local writes

    func markLocalUserData(
        itemID: String,
        isFavorite: Bool? = nil,
        isPlayed: Bool? = nil,
        playbackPositionTicks: Int? = nil
    ) async {
        guard let database else { return }
        await database.markLocalUserData(
            itemID: itemID,
            isFavorite: isFavorite,
            isPlayed: isPlayed,
            playbackPositionTicks: playbackPositionTicks
        )
    }

}
