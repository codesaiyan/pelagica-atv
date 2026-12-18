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

/// Off-main-actor sync worker. Network fetches, DTO parsing, JSON encoding and
/// change callbacks for each page run here, not on the MainActor.
nonisolated final class MirrorSyncEngine: Sendable {
    private let database: MirrorDatabase
    private let client: JellyfinClient
    private let userID: String
    private let isPlaying: @Sendable () async -> Bool
    private let onNextUpRefresh: @Sendable () async -> Void
    private let onError: @Sendable (String) async -> Void

    private static let pageSize = 500
    private static let maxPages = 2000
    private static let coldPageSize = 200
    private static let coldStartDelay = Duration.seconds(2)
    private static let coldPagesPerSlice = 2
    private static let coldPagePause = Duration.milliseconds(250)
    private static let deltaCooldown: TimeInterval = 900
    private static let progressCooldown: TimeInterval = 900
    private static let progressLimit = 20
    private static let viewsCooldown: TimeInterval = 300
    private static let reconcileCooldown: TimeInterval = 900
    private static let favoritesCooldown: TimeInterval = 600
    private static let userStateCooldown: TimeInterval = 900

    private static let mirrorFields: [ItemFields] = [
        .overview, .originalTitle, .parentID, .sortName, .genres, .dateCreated
    ]

    private static let mirrorImageTypes: [ImageType] = [.primary, .backdrop, .thumb, .logo]

    init(
        database: MirrorDatabase,
        client: JellyfinClient,
        userID: String,
        isPlaying: @escaping @Sendable () async -> Bool,
        onNextUpRefresh: @escaping @Sendable () async -> Void,
        onError: @escaping @Sendable (String) async -> Void
    ) {
        self.database = database
        self.client = client
        self.userID = userID
        self.isPlaying = isPlaying
        self.onNextUpRefresh = onNextUpRefresh
        self.onError = onError
    }

    /// Refreshes views, progress rows, deltas and reconcile for the active profile.
    /// Returns true when a cold job still has slices left to run later.
    @concurrent func runSync() async -> Bool {
        let now = Date().timeIntervalSince1970
        let wasWarm = await database.meta("last_full_sync") != nil

        guard !Task.isCancelled, await waitWhilePlaying() else { return false }

        if wasWarm {
            if !(await recent("last_progress_sync", within: Self.progressCooldown, now: now)) {
                await syncProgress()
            }
            var views = await loadViewsForSync(now: now)
            if views == nil {
                views = await database.views()
            }
            let loadedViews = views ?? []
            if !(await recent("last_delta_sync", within: Self.deltaCooldown, now: now)) {
                await syncDelta()
            }
            if !(await recent("last_reconcile_sync", within: Self.reconcileCooldown, now: now)) {
                for view in loadedViews where view.isSupportedLibrary {
                    guard !Task.isCancelled, await waitWhilePlaying() else { return false }
                    let matched = await reconcileLibrary(view: view)
                    if !matched {
                        if await database.meta("library_home_ready_\(view.id)") == nil {
                            _ = await syncHomeQuick(view: view)
                        }
                        let synced = await syncLibrary(view: view)
                        if synced && view.collection == .boxsets {
                            await syncBoxSetsMembership(viewID: view.id)
                        }
                    }
                }
                await database.setMeta("last_reconcile_sync", String(Date().timeIntervalSince1970))
            }
            if !(await recent("last_favorites_sync", within: Self.favoritesCooldown, now: now)) {
                await syncFavorites()
            }
            if !(await recent("last_user_state_sync", within: Self.userStateCooldown, now: now)) {
                await refreshUserState()
            }
            await database.ensureDeferredIndexes()
            return false
        }

        try? await Task.sleep(for: Self.coldStartDelay)
        guard !Task.isCancelled, await waitWhilePlaying() else { return false }
        guard let views = await loadViewsForSync(now: now) else { return false }
        return await runColdSlice(views: views, now: now)
    }

    private func loadViewsForSync(now: TimeInterval) async -> [MirrorView]? {
        if await recent("last_views_sync", within: Self.viewsCooldown, now: now) {
            return await database.views()
        }
        guard let fetched = await fetchViews() else { return nil }
        let changed = await database.replaceViews(fetched)
        await database.setMeta("last_views_sync", String(now))
        if changed {
            await database.clearMeta("last_reconcile_sync")
        }
        return fetched
    }

    private func recent(_ key: String, within interval: TimeInterval, now: TimeInterval) async -> Bool {
        guard let raw = await database.meta(key), let stamp = Double(raw) else { return false }
        return now - stamp < interval
    }

    /// Runs one small cold-start slice: Home rows first, then throttled library pages.
    private func runColdSlice(views: [MirrorView], now: TimeInterval) async -> Bool {
        if await database.meta("cold_progress_ready") == nil {
            await syncProgress()
            await database.setMeta("cold_progress_ready", String(now))
        }
        guard !Task.isCancelled, await waitWhilePlaying() else { return false }
        if await database.meta("cold_home_ready") == nil {
            guard await syncHomeQuick(views: views) else { return false }
            await database.setMeta("cold_home_ready", String(now))
        }

        var pagesLeft = Self.coldPagesPerSlice
        var allLibrariesDone = true
        for view in views where view.isSupportedLibrary {
            guard !Task.isCancelled, await waitWhilePlaying() else { return false }
            if await coldLibraryComplete(view) { continue }
            guard pagesLeft > 0 else {
                allLibrariesDone = false
                break
            }
            let slice = await syncLibrarySlice(view: view, maxPages: pagesLeft)
            pagesLeft -= slice.pagesUsed
            if slice.failed { return false }
            if !(await coldLibraryComplete(view)) {
                allLibrariesDone = false
                break
            }
        }

        if allLibrariesDone {
            let boxSetsDone: Bool
            if let boxSetView = views.first(where: { $0.collection == .boxsets }) {
                guard !Task.isCancelled, await waitWhilePlaying() else { return false }
                boxSetsDone = await syncNextBoxSetMembership(viewID: boxSetView.id)
            } else {
                boxSetsDone = true
            }
            if boxSetsDone {
                await syncFavorites()
                let finishedAt = String(Date().timeIntervalSince1970)
                await database.setMeta("last_full_sync", finishedAt)
                await database.setMeta("last_delta_sync", finishedAt)
                await database.setMeta("last_reconcile_sync", finishedAt)
                await database.setMeta("last_user_state_sync", finishedAt)
                await database.ensureDeferredIndexes()
                return false
            }
        }
        return true
    }

    private func coldLibraryComplete(_ view: MirrorView) async -> Bool {
        guard await database.meta("library_synced_\(view.id)") != nil else { return false }
        if view.collection == .tvshows {
            return await database.meta("library_detail_synced_\(view.id)") != nil
        }
        return true
    }

    /// Fetches the newest root items per library so Home has rows before the full walk.
    private func syncHomeQuick(views: [MirrorView]) async -> Bool {
        for view in views where view.isSupportedLibrary {
            guard !Task.isCancelled else { return false }
            if await database.meta("library_home_ready_\(view.id)") != nil { continue }
            guard await syncHomeQuick(view: view) else { return false }
        }
        return true
    }

    private func syncHomeQuick(view: MirrorView) async -> Bool {
        guard let collection = view.collection, let rootKind = Self.rootKind(for: collection) else { return false }
        var parameters = Paths.GetItemsParameters(userID: userID, startIndex: 0, limit: 20)
        parameters.isRecursive = true
        parameters.parentID = view.id
        parameters.includeItemTypes = [rootKind]
        parameters.sortBy = [.dateCreated]
        parameters.sortOrder = [.descending]
        parameters.fields = Self.mirrorFields
        parameters.enableUserData = true
        parameters.imageTypeLimit = 5
        parameters.enableImageTypes = Self.mirrorImageTypes
        parameters.enableTotalRecordCount = false
        parameters.enableImages = true
        let fetchStartedAt = Date()
        do {
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
            let items = result.items ?? []
            let records = items.compactMap { item in
                MirrorItemRecord(dto: item, libraryID: view.id, flattenParentTo: view.id)
            }
            guard await database.upsert(records, fetchStartedAt: fetchStartedAt) else { return false }
            await database.setMeta("library_home_ready_\(view.id)", String(fetchStartedAt.timeIntervalSince1970))
            return true
        } catch {
            await onError(String(describing: error))
            return false
        }
    }

    private struct ColdSliceResult {
        let pagesUsed: Int
        let completed: Bool
        let failed: Bool
    }

    /// Walks one phase (TV root, TV detail, or a single-type library) within a page budget.
    private func syncLibrarySlice(view: MirrorView, maxPages: Int) async -> ColdSliceResult {
        guard let collection = view.collection else {
            return ColdSliceResult(pagesUsed: 0, completed: true, failed: false)
        }
        let phase: String
        let kinds: [BaseItemKind]
        if collection == .tvshows {
            if await database.meta("library_synced_\(view.id)") == nil {
                phase = "root"
                kinds = [.series]
            } else if await database.meta("library_detail_synced_\(view.id)") == nil {
                phase = "detail"
                kinds = [.season, .episode]
            } else {
                return ColdSliceResult(pagesUsed: 0, completed: true, failed: false)
            }
        } else {
            if await database.meta("library_synced_\(view.id)") != nil {
                return ColdSliceResult(pagesUsed: 0, completed: true, failed: false)
            }
            phase = "root"
            kinds = Self.itemKinds(for: collection)
        }
        guard !kinds.isEmpty else {
            return ColdSliceResult(pagesUsed: 0, completed: true, failed: false)
        }

        let rootKind = Self.rootKind(for: collection)
        let cursorKey = "sync_cursor_\(view.id)_\(phase)"
        let sinceKey = "sync_since_rowid_\(view.id)_\(phase)"
        var startIndex = await database.meta(cursorKey).flatMap(Int.init) ?? 0
        let sinceRowID: Int64
        if let stored = await database.meta(sinceKey).flatMap(Int64.init) {
            sinceRowID = stored
        } else {
            sinceRowID = await database.maxItemRowID()
            await database.setMeta(sinceKey, String(sinceRowID))
        }
        if await database.meta(cursorKey) == nil {
            await database.clearSeenIDs(libraryID: view.id)
        }

        var pagesUsed = 0
        let fetchStartedAt = Date()
        while pagesUsed < maxPages {
            guard !Task.isCancelled, await waitWhilePlaying() else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: false)
            }
            var parameters = Paths.GetItemsParameters(
                userID: userID,
                startIndex: startIndex,
                limit: Self.coldPageSize
            )
            parameters.isRecursive = true
            parameters.sortOrder = [.ascending]
            parameters.parentID = view.id
            parameters.fields = Self.mirrorFields
            parameters.includeItemTypes = kinds
            parameters.sortBy = [.sortName]
            parameters.enableUserData = true
            parameters.imageTypeLimit = 5
            parameters.enableImageTypes = Self.mirrorImageTypes
            parameters.enableTotalRecordCount = false
            parameters.enableImages = true

            let result: BaseItemDtoQueryResult
            do {
                result = try await client.send(Paths.getItems(parameters: parameters)).value
            } catch {
                await onError(String(describing: error))
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: true)
            }
            guard !Task.isCancelled else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: false)
            }
            let items = result.items ?? []
            let records = items.compactMap { item in
                let flatten = item.type == rootKind ? view.id : nil
                return MirrorItemRecord(dto: item, libraryID: view.id, flattenParentTo: flatten)
            }
            guard await database.upsert(records, fetchStartedAt: fetchStartedAt) else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: true)
            }
            guard await database.addSeenIDs(libraryID: view.id, itemIDs: records.map(\.id)) else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: true)
            }
            pagesUsed += 1
            startIndex += items.count
            if items.count < Self.coldPageSize {
                let seen = await database.seenIDs(libraryID: view.id)
                _ = await database.pruneLibrary(
                    libraryID: view.id,
                    keeping: seen,
                    sinceRowID: sinceRowID,
                    itemTypes: kinds.map(\.rawValue)
                )
                await database.clearSeenIDs(libraryID: view.id)
                await database.setMeta(cursorKey, "0")
                let stamp = String(Date().timeIntervalSince1970)
                if collection == .tvshows && phase == "detail" {
                    await database.setMeta("library_detail_synced_\(view.id)", stamp)
                } else {
                    await database.setMeta("library_synced_\(view.id)", stamp)
                }
                return ColdSliceResult(pagesUsed: pagesUsed, completed: true, failed: false)
            }
            await database.setMeta(cursorKey, String(startIndex))
            if pagesUsed < maxPages {
                try? await Task.sleep(for: Self.coldPagePause)
            }
        }
        return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: false)
    }

    /// Syncs one missing box-set membership per slice. Returns true when all are done.
    private func syncNextBoxSetMembership(viewID: String) async -> Bool {
        let ids = await database.boxSetIDs(libraryID: viewID)
        for id in ids {
            if await database.meta("boxset_synced_\(id)") == nil {
                await syncBoxSetMembership(boxSetID: id)
                break
            }
        }
        for id in ids {
            if await database.meta("boxset_synced_\(id)") == nil { return false }
        }
        return true
    }

    /// Refreshes Resume and Next Up. Used after a watch-state change.
    @concurrent func refreshProgress() async {
        guard await waitWhilePlaying() else { return }
        await syncProgress()
    }

    private func syncProgress() async {
        let resumeOK = await syncResume()
        let nextUpOK = await syncNextUp()
        if resumeOK && nextUpOK {
            await database.setMeta("last_progress_sync", String(Date().timeIntervalSince1970))
        }
    }

    private func fetchViews() async -> [MirrorView]? {
        do {
            let result = try await client.send(Paths.getUserViews(parameters: .init(
                userID: userID,
                isIncludeExternalContent: true,
                isIncludeHidden: true
            ))).value
            return (result.items ?? []).enumerated().compactMap { index, view in
                guard let id = view.id, !id.isEmpty else { return nil }
                return MirrorView(
                    id: id,
                    name: view.name ?? "",
                    collectionType: view.collectionType?.rawValue,
                    itemType: view.type?.rawValue,
                    sortIndex: index
                )
            }
        } catch {
            await onError(String(describing: error))
            return nil
        }
    }

    private func syncResume() async -> Bool {
        let startedAt = Date()
        do {
            let result = try await client.send(Paths.getResumeItems(parameters: .init(
                userID: userID,
                limit: Self.progressLimit,
                fields: Self.mirrorFields,
                enableUserData: true,
                imageTypeLimit: 1,
                enableImageTypes: [.backdrop],
                includeItemTypes: [.movie, .episode],
                enableTotalRecordCount: false
            ))).value
            let records = (result.items ?? []).enumerated().compactMap { index, item in
                MirrorItemRecord(dto: item, resumeRank: index)
            }
            return await database.replaceResume(records, fetchStartedAt: startedAt)
        } catch {
            await onError(String(describing: error))
            return false
        }
    }

    private func syncNextUp() async -> Bool {
        let startedAt = Date()
        do {
            let result = try await client.send(Paths.getNextUp(parameters: .init(
                userID: userID,
                limit: Self.progressLimit,
                fields: Self.mirrorFields,
                imageTypeLimit: 1,
                enableImageTypes: [.backdrop],
                enableUserData: true,
                enableTotalRecordCount: false
            ))).value
            let records = (result.items ?? []).enumerated().compactMap { index, item in
                MirrorItemRecord(dto: item, nextUpRank: index)
            }
            return await database.replaceNextUp(records, fetchStartedAt: startedAt)
        } catch {
            await onError(String(describing: error))
            return false
        }
    }

    /// Walks one library until a page is short, then prunes only after the full walk.
    private func syncLibrary(view: MirrorView) async -> Bool {
        guard let collection = view.collection else { return false }
        let kinds = Self.itemKinds(for: collection)
        guard !kinds.isEmpty else { return false }
        let rootKind = Self.rootKind(for: collection)
        let startedAt = Date()
        var seen = Set<String>()
        let sinceRowID = await database.maxItemRowID()
        var startIndex = 0
        var pages = 0
        var complete = false

        while pages < Self.maxPages {
            guard !Task.isCancelled, await waitWhilePlaying() else { return false }

            var parameters = Paths.GetItemsParameters(
                userID: userID,
                startIndex: startIndex,
                limit: Self.pageSize
            )
            parameters.isRecursive = true
            parameters.sortOrder = [.ascending]
            parameters.parentID = view.id
            parameters.fields = Self.mirrorFields
            parameters.includeItemTypes = kinds
            parameters.sortBy = [.sortName]
            parameters.enableUserData = true
            parameters.imageTypeLimit = 5
            parameters.enableImageTypes = Self.mirrorImageTypes
            parameters.enableTotalRecordCount = false
            parameters.enableImages = true

            let result: BaseItemDtoQueryResult
            do {
                result = try await client.send(Paths.getItems(parameters: parameters)).value
            } catch {
                await onError(String(describing: error))
                return false
            }
            guard !Task.isCancelled else { return false }
            let items = result.items ?? []
            let records = items.compactMap { item in
                let flatten = item.type == rootKind ? view.id : nil
                return MirrorItemRecord(dto: item, libraryID: view.id, flattenParentTo: flatten)
            }
            guard await database.upsert(records, fetchStartedAt: startedAt) else { return false }
            seen.formUnion(records.map(\.id))
            if items.count < Self.pageSize {
                complete = true
                break
            }
            startIndex += items.count
            pages += 1
        }
        guard complete else { return false }
        _ = await database.pruneLibrary(libraryID: view.id, keeping: seen, sinceRowID: sinceRowID)
        let stamp = String(Date().timeIntervalSince1970)
        await database.setMeta("library_synced_\(view.id)", stamp)
        if collection == .tvshows {
            await database.setMeta("library_detail_synced_\(view.id)", stamp)
        }
        return true
    }

    private func reconcileLibrary(view: MirrorView) async -> Bool {
        guard let collection = view.collection else { return true }
        let kinds = Self.itemKinds(for: collection)
        guard !kinds.isEmpty else { return true }
        guard await database.isLibrarySynced(view.id) else { return false }
        do {
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: 0, limit: 1)
            parameters.isRecursive = true
            parameters.parentID = view.id
            parameters.includeItemTypes = kinds
            parameters.sortBy = [.dateCreated]
            parameters.sortOrder = [.descending]
            parameters.enableUserData = false
            parameters.enableImages = false
            parameters.enableTotalRecordCount = true
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
            guard let serverCount = result.totalRecordCount else { return false }
            let localCount = await database.itemCount(libraryID: view.id, itemTypes: kinds.map(\.rawValue))
            if serverCount != localCount { return false }
            let serverNewest = result.items?.first?.dateCreated?.timeIntervalSince1970
            let localNewest = await database.latestDateCreated(libraryID: view.id, itemTypes: kinds.map(\.rawValue))
            switch (serverNewest, localNewest) {
            case (nil, nil):
                return true
            case let (server?, local?):
                return abs(server - local) < 0.001
            default:
                return false
            }
        } catch {
            await onError(String(describing: error))
            return true
        }
    }

    private func syncFavorites() async {
        let startedAt = Date()
        var favoriteIDs = Set<String>()
        var startIndex = 0
        var pages = 0
        var complete = false
        while pages < Self.maxPages {
            guard !Task.isCancelled, await waitWhilePlaying() else { return }
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: startIndex, limit: Self.pageSize)
            parameters.isRecursive = true
            parameters.includeItemTypes = [.movie, .series]
            parameters.filters = [.isFavorite]
            parameters.sortBy = [.sortName]
            parameters.sortOrder = [.ascending]
            parameters.fields = Self.mirrorFields
            parameters.enableUserData = true
            parameters.imageTypeLimit = 5
            parameters.enableImageTypes = Self.mirrorImageTypes
            parameters.enableTotalRecordCount = false
            parameters.enableImages = true
            do {
                let result = try await client.send(Paths.getItems(parameters: parameters)).value
                let items = result.items ?? []
                let records = items.compactMap { MirrorItemRecord(dto: $0) }
                guard await database.upsert(records, fetchStartedAt: startedAt) else { return }
                favoriteIDs.formUnion(records.map(\.id))
                if items.count < Self.pageSize {
                    complete = true
                    break
                }
                startIndex += items.count
                pages += 1
            } catch {
                await onError(String(describing: error))
                return
            }
        }
        guard complete else { return }
        _ = await database.setFavoriteIDs(favoriteIDs, since: startedAt)
        await database.setMeta("last_favorites_sync", String(Date().timeIntervalSince1970))
    }

    private func syncDelta() async {
        guard let cursor = await database.meta("last_delta_sync").flatMap(Double.init) else { return }
        let passStartedAt = Date()
        let since = Date(timeIntervalSince1970: cursor - 300)
        var startIndex = 0
        var pages = 0
        var changed = false
        var complete = false
        while pages < Self.maxPages {
            guard !Task.isCancelled, await waitWhilePlaying() else { return }
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: startIndex, limit: Self.pageSize)
            parameters.isRecursive = true
            parameters.sortBy = [.sortName]
            parameters.sortOrder = [.ascending]
            parameters.minDateLastSaved = since
            parameters.fields = Self.mirrorFields
            parameters.enableUserData = true
            parameters.imageTypeLimit = 5
            parameters.enableImageTypes = Self.mirrorImageTypes
            parameters.enableTotalRecordCount = false
            parameters.enableImages = true
            do {
                let result = try await client.send(Paths.getItems(parameters: parameters)).value
                let items = result.items ?? []
                let records = await recordsForLive(items)
                guard await database.upsert(records, fetchStartedAt: passStartedAt) else { return }
                if !records.isEmpty { changed = true }
                if items.count < Self.pageSize {
                    complete = true
                    break
                }
                startIndex += items.count
                pages += 1
            } catch {
                await onError(String(describing: error))
                return
            }
        }
        guard complete else { return }
        await database.setMeta("last_delta_sync", String(passStartedAt.timeIntervalSince1970))
        if changed {
            await onNextUpRefresh()
        }
    }

    // MARK: - WebSocket deltas

    @concurrent func applyLibraryChanged(added: [String], updated: [String], removed: [String]) async {
        guard await waitWhilePlaying() else { return }
        let changed = Array(Set(added + updated)).sorted()
        var boxSetIDs = Set<String>()
        for start in stride(from: 0, to: changed.count, by: 200) {
            guard !Task.isCancelled, await waitWhilePlaying() else { return }
            let chunk = Array(changed[start..<min(start + 200, changed.count)])
            let fetchStartedAt = Date()
            guard let items = await fetchDTOs(ids: chunk) else { continue }
            for item in items where item.type == .boxSet {
                if let id = item.id { boxSetIDs.insert(id) }
            }
            let records = await recordsForLive(items)
            _ = await database.upsert(records, fetchStartedAt: fetchStartedAt)
        }
        if !removed.isEmpty {
            _ = await database.removeItems(ids: removed)
        }
        for boxSetID in boxSetIDs {
            await syncBoxSetMembership(boxSetID: boxSetID)
        }
        if !changed.isEmpty {
            await onNextUpRefresh()
        }
    }

    // MARK: - Box-set membership

    private func syncBoxSetsMembership(viewID: String) async {
        let ids = await database.boxSetIDs(libraryID: viewID)
        for id in ids {
            guard !Task.isCancelled else { return }
            await syncBoxSetMembership(boxSetID: id)
        }
    }

    private func syncBoxSetMembership(boxSetID: String) async {
        var startIndex = 0
        var members: [(String, Int)] = []
        var pages = 0
        var complete = false
        while pages < 100 {
            guard !Task.isCancelled, await waitWhilePlaying() else { return }
            let fetchStartedAt = Date()
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: startIndex, limit: Self.pageSize)
            parameters.parentID = boxSetID
            parameters.isRecursive = false
            parameters.fields = Self.mirrorFields
            parameters.enableUserData = true
            parameters.imageTypeLimit = 5
            parameters.enableImageTypes = Self.mirrorImageTypes
            parameters.enableImages = true
            parameters.enableTotalRecordCount = true
            do {
                let result = try await client.send(Paths.getItems(parameters: parameters)).value
                let items = result.items ?? []
                let records = items.compactMap { MirrorItemRecord(dto: $0, libraryID: nil) }
                guard await database.upsert(records, fetchStartedAt: fetchStartedAt) else { return }
                for item in items {
                    if let id = item.id {
                        members.append((id, members.count))
                    }
                }
                let count = items.count
                startIndex += count
                pages += 1
                if let total = result.totalRecordCount {
                    if startIndex >= total {
                        complete = true
                        break
                    }
                    if count == 0 { return }
                } else if count < Self.pageSize {
                    complete = true
                    break
                }
            } catch {
                await onError(String(describing: error))
                return
            }
        }
        guard complete else { return }
        _ = await database.setCollectionMembers(collectionID: boxSetID, members: members)
    }

    // MARK: - User-state sweep

    private struct ResumeFetch {
        let dtos: [BaseItemDto]
        let ids: Set<String>
        let unknown: Bool
    }

    /// Reconciles watch state that changed elsewhere while disconnected. Only rows the mirror
    /// already has are re-fetched (plus their series/season parents); resume rows may insert.
    @concurrent func refreshUserState() async {
        guard await waitWhilePlaying() else { return }
        let since = Date()
        guard let serverPlayed = await fetchPlayedLeafIDs() else { return }
        let local = await database.localLeafState()
        let pending = await database.pendingLocalWriteIDs()
        let resume = await fetchResumeForSweep()
        let resumeUnknown = resume?.unknown ?? true
        let serverResume = resume?.ids ?? []
        var leaves = Set<String>()
        leaves.formUnion(serverPlayed.subtracting(local.played))
        leaves.formUnion(local.played.subtracting(serverPlayed))
        if !resumeUnknown {
            leaves.formUnion(local.inProgress.subtracting(serverResume))
        }
        leaves = leaves.filter { local.known.contains($0) && !pending.contains($0) }
        let parentIDs = await database.parentIDs(for: Array(leaves))
        var fetchIDs = leaves
        fetchIDs.formUnion(parentIDs)
        let drift: [BaseItemDto]
        if fetchIDs.isEmpty {
            drift = []
        } else if let fetched = await fetchDTOs(ids: Array(fetchIDs)) {
            drift = fetched
        } else {
            drift = []
        }
        let changed = await database.applyUserState(
            dtos: drift,
            resume: resume?.dtos ?? [],
            since: since,
            skip: pending
        )
        if !changed.isEmpty, await database.hasEpisode(among: changed) {
            await onNextUpRefresh()
        }
        await database.setMeta("last_user_state_sync", String(Date().timeIntervalSince1970))
    }

    private func fetchPlayedLeafIDs() async -> Set<String>? {
        var startIndex = 0
        var pages = 0
        var ids = Set<String>()
        var complete = false
        while pages < Self.maxPages {
            guard !Task.isCancelled, await waitWhilePlaying() else { return nil }
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: startIndex, limit: Self.pageSize)
            parameters.isRecursive = true
            parameters.includeItemTypes = [.movie, .episode]
            parameters.isPlayed = true
            parameters.sortBy = [.sortName]
            parameters.sortOrder = [.ascending]
            parameters.enableImages = false
            parameters.enableUserData = false
            parameters.enableTotalRecordCount = true
            do {
                let result = try await client.send(Paths.getItems(parameters: parameters)).value
                let items = result.items ?? []
                for item in items {
                    if let id = item.id { ids.insert(id) }
                }
                let count = items.count
                startIndex += count
                pages += 1
                if let total = result.totalRecordCount {
                    if startIndex >= total {
                        complete = true
                        break
                    }
                    if count == 0 { return nil }
                } else if count < Self.pageSize {
                    complete = true
                    break
                }
            } catch {
                await onError(String(describing: error))
                return nil
            }
        }
        return complete ? ids : nil
    }

    private func fetchResumeForSweep() async -> ResumeFetch? {
        do {
            let result = try await client.send(Paths.getResumeItems(parameters: .init(
                userID: userID,
                limit: 100,
                fields: Self.mirrorFields,
                enableUserData: true,
                imageTypeLimit: 1,
                enableImageTypes: [.backdrop],
                includeItemTypes: [.movie, .episode],
                enableTotalRecordCount: true
            ))).value
            let items = result.items ?? []
            let ids = Set(items.compactMap(\.id))
            let unknown = (result.totalRecordCount ?? 0) > items.count
            return ResumeFetch(dtos: items, ids: ids, unknown: unknown)
        } catch {
            await onError(String(describing: error))
            return nil
        }
    }

    private func fetchDTOs(ids: [String]) async -> [BaseItemDto]? {
        guard !ids.isEmpty else { return [] }
        var dtos: [BaseItemDto] = []
        for start in stride(from: 0, to: ids.count, by: 200) {
            guard !Task.isCancelled, await waitWhilePlaying() else { return nil }
            let chunk = Array(ids[start..<min(start + 200, ids.count)])
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: 0, limit: chunk.count)
            parameters.isRecursive = true
            parameters.ids = chunk
            parameters.fields = Self.mirrorFields
            parameters.enableUserData = true
            parameters.imageTypeLimit = 5
            parameters.enableImageTypes = Self.mirrorImageTypes
            parameters.enableImages = true
            parameters.enableTotalRecordCount = false
            do {
                let result = try await client.send(Paths.getItems(parameters: parameters)).value
                dtos.append(contentsOf: result.items ?? [])
            } catch {
                await onError(String(describing: error))
                return nil
            }
        }
        return dtos
    }

    /// Resolves each live item's owning library from mirror ancestors, then probes libraries.
    private func recordsForLive(_ items: [BaseItemDto]) async -> [MirrorItemRecord] {
        guard !items.isEmpty else { return [] }
        let views = await database.views()
        var collectionByView: [String: CollectionType] = [:]
        for view in views {
            if let collection = view.collection {
                collectionByView[view.id] = collection
            }
        }
        var candidates = Set<String>()
        for item in items {
            for id in [item.id, item.parentID, item.seriesID, item.seasonID].compactMap({ $0 }) where !id.isEmpty {
                candidates.insert(id)
            }
        }
        let knownLibraries = await database.libraryIDs(for: Array(candidates))
        var resolved: [String: String?] = [:]
        for item in items {
            guard let id = item.id, !id.isEmpty else { continue }
            var library: String? = knownLibraries[id]
            if library == nil {
                for ancestor in [item.seriesID, item.seasonID, item.parentID].compactMap({ $0 }) {
                    if let found = knownLibraries[ancestor] {
                        library = found
                        break
                    }
                    if collectionByView[ancestor] != nil {
                        library = ancestor
                        break
                    }
                }
            }
            resolved[id] = library
        }
        var unresolved = items.filter { item in
            guard let id = item.id else { return false }
            let library: String? = resolved[id] ?? nil
            return library == nil
        }
        if !unresolved.isEmpty {
            for view in views where view.isSupportedLibrary {
                guard !unresolved.isEmpty else { break }
                let allIDs = unresolved.compactMap(\.id)
                for start in stride(from: 0, to: allIDs.count, by: 200) {
                    guard !unresolved.isEmpty else { break }
                    let chunk = Array(allIDs[start..<min(start + 200, allIDs.count)])
                    let pending = chunk.filter { id in
                        let library: String? = resolved[id] ?? nil
                        return library == nil
                    }
                    guard !pending.isEmpty else { continue }
                    var parameters = Paths.GetItemsParameters(userID: userID, startIndex: 0, limit: pending.count)
                    parameters.parentID = view.id
                    parameters.isRecursive = true
                    parameters.ids = pending
                    parameters.enableImages = false
                    parameters.enableUserData = false
                    parameters.enableTotalRecordCount = false
                    if let result = try? await client.send(Paths.getItems(parameters: parameters)).value {
                        let foundIDs = Set((result.items ?? []).compactMap(\.id))
                        for id in foundIDs where resolved[id] != nil {
                            resolved[id] = view.id
                        }
                        unresolved.removeAll { item in
                            guard let id = item.id else { return false }
                            return foundIDs.contains(id)
                        }
                    }
                }
            }
        }
        return items.compactMap { item in
            guard let id = item.id else { return nil }
            let library: String? = resolved[id] ?? nil
            var flattenParent: String? = nil
            if let library, let collection = collectionByView[library],
               let root = Self.rootKind(for: collection), item.type == root {
                flattenParent = library
            }
            return MirrorItemRecord(dto: item, libraryID: library, flattenParentTo: flattenParent)
        }
    }

    // MARK: - Helpers

    private func waitWhilePlaying() async -> Bool {
        while await isPlaying() {
            if Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return !Task.isCancelled
    }

    private static func itemKinds(for collection: CollectionType) -> [BaseItemKind] {
        switch collection {
        case .movies: [.movie]
        case .tvshows: [.series, .season, .episode]
        case .boxsets: [.boxSet]
        default: []
        }
    }

    private static func rootKind(for collection: CollectionType) -> BaseItemKind? {
        switch collection {
        case .movies: .movie
        case .tvshows: .series
        case .boxsets: .boxSet
        default: nil
        }
    }
}
