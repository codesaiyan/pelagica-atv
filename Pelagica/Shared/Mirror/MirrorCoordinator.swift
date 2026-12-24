//
//  MirrorCoordinator.swift
//  Pelagica
//
//  Owns the active profile's mirror and background sync. View models read
//  local snapshots from here. Network fails fall back to nil.
//

import Foundation
import Get
import JellyfinAPI
import Observation

@MainActor
@Observable
final class MirrorCoordinator {
    private(set) var revision = 0
    /// Bumped only for mirror changes that can alter Home rows.
    private(set) var homeRevision = 0
    private(set) var lastChange: MirrorChange?
    private(set) var isSyncing = false
    private(set) var lastError: String?

    /// Set by AppState. Low-priority sync waits while the player is open.
    var isPlaying: () -> Bool = { false }
    /// Set by AppState. While true, live events replace most background polling.
    var isSocketConnected: () -> Bool = { false }

    // Internal so MirrorCoordinator+Lifecycle.swift can drive them.
    var database: MirrorDatabase?
    var activeProfile: Profile?
    var activeClient: JellyfinClient?
    var activeUser: UserDto?
    var syncTask: Task<Void, Never>?
    var nextUpTask: Task<Void, Never>?
    var changeTask: Task<Void, Never>?
    var coldContinuationTask: Task<Void, Never>?
    var viewsRefreshTask: Task<Void, Never>?
    private var openWaiters: [CheckedContinuation<Void, Never>] = []
    /// Serializes stop cleanup, file deletion, cache clear and database open.
    var lifecycleTask: Task<Void, Never>?
    /// Bumped on every stop, so stopped work cannot write after it.
    var lifecycleGeneration = 0
    /// Tasks started from WebSocket events, so stop can cancel and wait for them.
    var eventTasks: [Int: Task<Void, Never>] = [:]
    var eventSequence = 0
    var pendingChangeKind: MirrorChange.Kind?
    var changeFlushTask: Task<Void, Never>?
    @ObservationIgnored var isPaused = false
    @ObservationIgnored var progressDirty = false
    @ObservationIgnored var pauseDrainTasks: [Task<Void, Never>] = []
    let clock: any Clock<Duration>

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    private static let rowLimit = 10
    private static let continueLimit = 20
    private static let nextUpCooldown = Duration.milliseconds(1500)
    static let coldSlicePause = Duration.seconds(10)

    func setSyncing(_ value: Bool) {
        isSyncing = value
    }

    func diskUsage() async -> Int {
        await Task.detached(priority: .utility) {
            MirrorDatabase.diskUsage(profileID: nil)
        }.value
    }

    /// Refreshes views, progress rows, deltas and reconcile for the active profile.
    func refresh() {
        guard !isPaused, syncTask == nil || !isSyncing,
              let profile = activeProfile,
              let client = activeClient,
              let user = activeUser else { return }
        coldContinuationTask?.cancel()
        coldContinuationTask = nil
        syncTask?.cancel()
        let generation = lifecycleGeneration
        syncTask = Task { await runSync(profile: profile, client: client, user: user, generation: generation) }
    }

    /// Marks progress dirty after a watch-state change and schedules one debounced refresh.
    /// Home can run the refresh sooner when it becomes visible.
    func requestNextUpRefresh() {
        progressDirty = true
        nextUpTask?.cancel()
        nextUpTask = nil
        guard !isPaused, activeProfile != nil else { return }
        let clock = self.clock
        nextUpTask = Task { [weak self] in
            try? await clock.sleep(for: Self.nextUpCooldown)
            guard !Task.isCancelled, let self else { return }
            self.nextUpTask = nil
            await self.refreshProgressIfNeeded()
        }
    }

    /// Runs the pending progress refresh once, when Home is visible and not playing.
    func refreshProgressIfNeeded() async {
        guard progressDirty else { return }
        guard !isPaused, !isPlaying(), database != nil, activeProfile != nil, activeClient != nil else {
            return
        }
        progressDirty = false
        nextUpTask?.cancel()
        nextUpTask = nil
        await refreshProgressOnly()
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
        guard !isPaused else { return }
        let added = info.itemsAdded ?? []
        let updated = info.itemsUpdated ?? []
        let removed = info.itemsRemoved ?? []
        let foldersChanged = !(info.foldersAddedTo ?? []).isEmpty || !(info.foldersRemovedFrom ?? []).isEmpty
        guard foldersChanged || !added.isEmpty || !updated.isEmpty || !removed.isEmpty else { return }
        if foldersChanged {
            scheduleViewsRefresh()
        }
        guard !added.isEmpty || !updated.isEmpty || !removed.isEmpty else { return }
        launchEventTask { [weak self] in
            guard let self,
                  let database = self.database,
                  let profile = self.activeProfile,
                  let client = self.activeClient else { return }
            let engine = self.makeEngine(database: database, client: client, userID: profile.userID)
            await engine.applyLibraryChanged(added: added, updated: updated, removed: removed)
        }
    }

    /// Applies a WebSocket `UserDataChanged` patch. A real watch change schedules one progress
    /// refresh; a favorite-only change updates the mirror and Favorites view without API work.
    func handleUserDataChanged(_ updates: [UserItemDataDto]) {
        guard !isPaused, let database, !updates.isEmpty else { return }
        launchEventTask { [weak self] in
            let result = await database.applyUserDataResult(updates)
            guard let self, !result.changedIDs.isEmpty, result.watchChanged else { return }
            self.requestNextUpRefresh()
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
            },
            clock: clock,
            isSocketConnected: { [weak self] in
                guard let self else { return false }
                return await self.socketIsConnectedNow()
            }
        )
    }

    func openAndSync(
        profile: Profile,
        client: JellyfinClient,
        user: UserDto,
        generation: Int,
        previousCleanup: Task<Void, Never>?
    ) async {
        await previousCleanup?.value
        guard !Task.isCancelled, generation == lifecycleGeneration, activeProfile?.id == profile.id else {
            finishOpening()
            return
        }
        isSyncing = true
        defer { if generation == lifecycleGeneration { isSyncing = false } }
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
        guard !Task.isCancelled, generation == lifecycleGeneration, activeProfile?.id == profileID else {
            finishOpening()
            return
        }
        database = opened
        finishOpening()
        startChangeListener(database: opened)
        bump(.views)
        guard !isPaused, !Task.isCancelled, generation == lifecycleGeneration,
              activeProfile?.id == profileID else { return }
        await forceCatchUp(includeLibraries: true)
        await runSync(profile: profile, client: client, user: user, generation: generation)
    }

    private func startChangeListener(database: MirrorDatabase) {
        changeTask?.cancel()
        changeTask = Task { [weak self] in
            let stream = await database.changes()
            for await kind in stream {
                guard !Task.isCancelled else { break }
                self?.receiveChange(kind)
            }
        }
    }

    private func runSync(profile: Profile, client: JellyfinClient, user: UserDto, generation: Int) async {
        guard !isPaused, generation == lifecycleGeneration, let database else { return }
        isSyncing = true
        defer { if generation == lifecycleGeneration { isSyncing = false } }
        lastError = nil
        let engine = makeEngine(database: database, client: client, userID: profile.userID)
        let hasMoreColdWork = await engine.runSync()
        guard !Task.isCancelled, generation == lifecycleGeneration, !isPaused else { return }
        if hasMoreColdWork {
            _ = await database.checkpointIfWALExceedsLimit()
            guard !Task.isCancelled, generation == lifecycleGeneration, !isPaused else { return }
            scheduleColdContinuation()
            return
        }
        await database.runMaintenance()
        guard !Task.isCancelled, generation == lifecycleGeneration, !isPaused else { return }
    }

    private func isPlayingNow() -> Bool {
        isPlaying()
    }

    private func socketIsConnectedNow() -> Bool {
        isSocketConnected()
    }

    private func setError(_ message: String) {
        lastError = message
    }

    func bump(_ kind: MirrorChange.Kind) {
        revision += 1
        if kind.affectsHome { homeRevision += 1 }
        lastChange = MirrorChange(kind: kind, revision: revision)
    }

    /// Resumes sync after the app becomes active, once cancelled work has unwound.
    func resumeSync() async {
        guard isPaused else {
            refresh()
            return
        }
        isPaused = false
        let previous = syncTask
        await previous?.value
        guard !isPaused else { return }
        refresh()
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

    func finishOpening() {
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

    func boxSetItems(
        boxSetID: String,
        afterItemID: String?,
        limit: Int
    ) async -> MirrorLibraryPage? {
        guard let database else { return nil }
        return await database.boxSetItems(
            boxSetID: boxSetID,
            afterItemID: afterItemID,
            limit: limit
        )
    }

    // MARK: - Local writes

    /// Stores a full detail answer in the mirror. Used when the mirror row or its cast was missing.
    func enrichItem(_ dto: BaseItemDto) async {
        guard let database else { return }
        let candidates = [dto.seriesID, dto.seasonID, dto.parentID].compactMap { $0 }
        var libraryID: String?
        if !candidates.isEmpty {
            let libraries = await database.libraryIDs(for: candidates)
            libraryID = candidates.compactMap { libraries[$0] }.first
        }
        if libraryID == nil, let parentID = dto.parentID {
            let views = await database.views()
            if views.contains(where: { $0.id == parentID }) {
                libraryID = parentID
            }
        }
        _ = await database.enrichItem(dto, libraryID: libraryID)
    }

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
