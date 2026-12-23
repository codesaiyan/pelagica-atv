//
//  MirrorSyncEngine.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

/// Off-main-actor sync worker. Network fetches, DTO parsing, JSON encoding and
/// change callbacks for each page run here, not on the MainActor.
///
/// Entry points called from the MainActor (`runSync`, `refreshProgress`,
/// `applyLibraryChanged`, `refreshUserState`) are `@concurrent`. Internal async helpers inherit
/// off-main execution from them. Mark any new entry point `@concurrent`, or a call from the
/// MainActor will run it on the MainActor.
nonisolated final class MirrorSyncEngine: Sendable {
    let database: MirrorDatabase
    let client: JellyfinClient
    let userID: String
    let isPlaying: @Sendable () async -> Bool
    let onNextUpRefresh: @Sendable () async -> Void
    let onError: @Sendable (String) async -> Void
    let clock: any Clock<Duration>

    static let pageSize = 500
    static let maxPages = 2000
    static let coldPageSize = 200
    static let coldStartDelay = Duration.seconds(2)
    static let coldPagesPerSlice = 2
    static let coldPagePause = Duration.milliseconds(250)
    static let deltaCooldown: TimeInterval = 900
    static let progressCooldown: TimeInterval = 900
    static let progressLimit = 20
    static let viewsCooldown: TimeInterval = 300
    static let reconcileCooldown: TimeInterval = 900
    static let favoritesCooldown: TimeInterval = 600
    static let userStateCooldown: TimeInterval = 900

    static let mirrorFields: [ItemFields] = [
        .overview, .originalTitle, .parentID, .sortName, .genres, .dateCreated, .people
    ]

    static let mirrorImageTypes: [ImageType] = [.primary, .backdrop, .thumb, .logo]

    init(
        database: MirrorDatabase,
        client: JellyfinClient,
        userID: String,
        isPlaying: @escaping @Sendable () async -> Bool,
        onNextUpRefresh: @escaping @Sendable () async -> Void,
        onError: @escaping @Sendable (String) async -> Void,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.database = database
        self.client = client
        self.userID = userID
        self.isPlaying = isPlaying
        self.onNextUpRefresh = onNextUpRefresh
        self.onError = onError
        self.clock = clock
    }

}

extension MirrorSyncEngine {

    /// Refreshes views, progress rows, deltas and reconcile for the active profile.
    /// Returns true when a cold job still has slices left to run later.
    @concurrent func runSync() async -> Bool {
        let now = Date().timeIntervalSince1970
        let wasWarm = await database.meta("last_full_sync") != nil

        guard !Task.isCancelled, await waitWhilePlaying() else { return false }

        if wasWarm {
            return await runWarmSync(now: now)
        }

        try? await clock.sleep(for: Self.coldStartDelay)
        guard !Task.isCancelled, await waitWhilePlaying() else { return false }
        guard let views = await loadViewsForSync(now: now) else { return false }
        return await runColdSlice(views: views, now: now)
    }

    func runWarmSync(now: TimeInterval) async -> Bool {
        if !(await recent("last_progress_sync", within: Self.progressCooldown, now: now)) {
            await syncProgress()
        }
        var views = await loadViewsForSync(now: now)
        if views == nil {
            views = await database.views()
        }
        if !(await recent("last_delta_sync", within: Self.deltaCooldown, now: now)) {
            await syncDelta()
        }
        guard await reconcileLibrariesIfNeeded(views ?? [], now: now) else { return false }
        if !(await recent("last_favorites_sync", within: Self.favoritesCooldown, now: now)) {
            await syncFavorites()
        }
        if !(await recent("last_user_state_sync", within: Self.userStateCooldown, now: now)) {
            await refreshUserState()
        }
        await database.ensureDeferredIndexes()
        return false
    }

    func reconcileLibrariesIfNeeded(_ views: [MirrorView], now: TimeInterval) async -> Bool {
        if await recent("last_reconcile_sync", within: Self.reconcileCooldown, now: now) {
            return true
        }
        for view in views where view.isSupportedLibrary {
            guard !Task.isCancelled, await waitWhilePlaying() else { return false }
            let matched = await reconcileLibrary(view: view)
            if matched { continue }
            if await database.meta("library_home_ready_\(view.id)") == nil {
                _ = await syncHomeQuick(view: view)
            }
            let synced = await syncLibrary(view: view)
            if synced && view.collection == .boxsets {
                await syncBoxSetsMembership(viewID: view.id)
            }
        }
        await database.setMeta("last_reconcile_sync", String(Date().timeIntervalSince1970))
        return true
    }

    func loadViewsForSync(now: TimeInterval) async -> [MirrorView]? {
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

    func recent(_ key: String, within interval: TimeInterval, now: TimeInterval) async -> Bool {
        guard let raw = await database.meta(key), let stamp = Double(raw) else { return false }
        return now - stamp < interval
    }

    /// Runs one small cold-start slice: Home rows first, then throttled library pages.
    func runColdSlice(views: [MirrorView], now: TimeInterval) async -> Bool {
        if await database.meta("cold_progress_ready") == nil {
            await syncProgress()
            await database.setMeta("cold_progress_ready", String(now))
        }
        guard !Task.isCancelled, await waitWhilePlaying() else { return false }
        if await database.meta("cold_home_ready") == nil {
            guard await syncHomeQuick(views: views) else { return false }
            await database.setMeta("cold_home_ready", String(now))
        }

        let slices = await runColdLibrarySlices(views: views)
        guard slices.continued else { return false }
        if slices.allLibrariesDone, await finishColdSyncIfNeeded(views: views) {
            return false
        }
        return true
    }

    struct ColdLibrarySlicesResult {
        let continued: Bool
        let allLibrariesDone: Bool
    }

    func runColdLibrarySlices(views: [MirrorView]) async -> ColdLibrarySlicesResult {
        var pagesLeft = Self.coldPagesPerSlice
        for view in views where view.isSupportedLibrary {
            guard !Task.isCancelled, await waitWhilePlaying() else {
                return .init(continued: false, allLibrariesDone: false)
            }
            if await coldLibraryComplete(view) { continue }
            guard pagesLeft > 0 else { return .init(continued: true, allLibrariesDone: false) }
            let slice = await syncLibrarySlice(view: view, maxPages: pagesLeft)
            pagesLeft -= slice.pagesUsed
            if slice.failed { return .init(continued: false, allLibrariesDone: false) }
            if !(await coldLibraryComplete(view)) {
                return .init(continued: true, allLibrariesDone: false)
            }
        }
        return .init(continued: true, allLibrariesDone: true)
    }

    func finishColdSyncIfNeeded(views: [MirrorView]) async -> Bool {
        if let boxSetView = views.first(where: { $0.collection == .boxsets }) {
            guard !Task.isCancelled, await waitWhilePlaying() else { return true }
            guard await syncNextBoxSetMembership(viewID: boxSetView.id) else { return false }
        }
        await syncFavorites()
        let finishedAt = String(Date().timeIntervalSince1970)
        await database.setMeta("last_full_sync", finishedAt)
        await database.setMeta("last_delta_sync", finishedAt)
        await database.setMeta("last_reconcile_sync", finishedAt)
        await database.setMeta("last_user_state_sync", finishedAt)
        await database.ensureDeferredIndexes()
        return true
    }

    func coldLibraryComplete(_ view: MirrorView) async -> Bool {
        guard await database.meta("library_synced_\(view.id)") != nil else { return false }
        if view.collection == .tvshows {
            return await database.meta("library_detail_synced_\(view.id)") != nil
        }
        return true
    }

    /// Fetches the newest root items per library so Home has rows before the full walk.
    func syncHomeQuick(views: [MirrorView]) async -> Bool {
        for view in views where view.isSupportedLibrary {
            guard !Task.isCancelled else { return false }
            if await database.meta("library_home_ready_\(view.id)") != nil { continue }
            guard await syncHomeQuick(view: view) else { return false }
        }
        return true
    }

    func syncHomeQuick(view: MirrorView) async -> Bool {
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
            let encoder = MirrorJSON.makeEncoder()
            let records = items.compactMap { item in
                MirrorItemRecord(
                    dto: item, libraryID: view.id, flattenParentTo: view.id, encoder: encoder
                )
            }
            guard await database.upsert(records, fetchStartedAt: fetchStartedAt) else { return false }
            await database.setMeta("library_home_ready_\(view.id)", String(fetchStartedAt.timeIntervalSince1970))
            return true
        } catch {
            await onError(String(describing: error))
            return false
        }
    }

    struct ColdSliceResult {
        let pagesUsed: Int
        let completed: Bool
        let failed: Bool
    }

    struct LibrarySliceSetup {
        let collection: CollectionType
        let phase: String
        let kinds: [BaseItemKind]
        let rootKind: BaseItemKind?
        let cursorKey: String
        let sinceRowID: Int64
    }

    /// Walks one phase (TV root, TV detail, or a single-type library) within a page budget.
    func syncLibrarySlice(view: MirrorView, maxPages: Int) async -> ColdSliceResult {
        guard let setup = await prepareLibrarySlice(view: view) else {
            return ColdSliceResult(pagesUsed: 0, completed: true, failed: false)
        }
        var startIndex = await database.meta(setup.cursorKey).flatMap(Int.init) ?? 0
        var pagesUsed = 0
        let fetchStartedAt = Date()
        while pagesUsed < maxPages {
            guard !Task.isCancelled, await waitWhilePlaying() else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: false)
            }
            let parameters = sliceParameters(viewID: view.id, setup: setup, startIndex: startIndex)
            guard let items = await fetchSliceItems(parameters) else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: true)
            }
            guard !Task.isCancelled else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: false)
            }
            guard await storeSlicePage(items, viewID: view.id, setup: setup, fetchStartedAt: fetchStartedAt) else {
                return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: true)
            }
            pagesUsed += 1
            startIndex += items.count
            if items.count < Self.coldPageSize {
                await finishLibrarySlice(setup, viewID: view.id)
                return ColdSliceResult(pagesUsed: pagesUsed, completed: true, failed: false)
            }
            await database.setMeta(setup.cursorKey, String(startIndex))
            if pagesUsed < maxPages {
                try? await clock.sleep(for: Self.coldPagePause)
            }
        }
        return ColdSliceResult(pagesUsed: pagesUsed, completed: false, failed: false)
    }

    func prepareLibrarySlice(view: MirrorView) async -> LibrarySliceSetup? {
        guard let collection = view.collection,
              let phaseInfo = await librarySlicePhase(for: collection, viewID: view.id),
              !phaseInfo.kinds.isEmpty else { return nil }
        let cursorKey = "sync_cursor_\(view.id)_\(phaseInfo.phase)"
        let sinceKey = "sync_since_rowid_\(view.id)_\(phaseInfo.phase)"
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
        return LibrarySliceSetup(
            collection: collection,
            phase: phaseInfo.phase,
            kinds: phaseInfo.kinds,
            rootKind: Self.rootKind(for: collection),
            cursorKey: cursorKey,
            sinceRowID: sinceRowID
        )
    }

    func librarySlicePhase(
        for collection: CollectionType,
        viewID: String
    ) async -> (phase: String, kinds: [BaseItemKind])? {
        if collection == .tvshows {
            if await database.meta("library_synced_\(viewID)") == nil {
                return ("root", [.series])
            }
            if await database.meta("library_detail_synced_\(viewID)") == nil {
                return ("detail", [.season, .episode])
            }
            return nil
        }
        if await database.meta("library_synced_\(viewID)") != nil {
            return nil
        }
        return ("root", Self.itemKinds(for: collection))
    }

    func sliceParameters(
        viewID: String,
        setup: LibrarySliceSetup,
        startIndex: Int
    ) -> Paths.GetItemsParameters {
        var parameters = Paths.GetItemsParameters(
            userID: userID,
            startIndex: startIndex,
            limit: Self.coldPageSize
        )
        parameters.isRecursive = true
        parameters.sortOrder = [.ascending]
        parameters.parentID = viewID
        parameters.fields = Self.mirrorFields
        parameters.includeItemTypes = setup.kinds
        parameters.sortBy = [.sortName]
        parameters.enableUserData = true
        parameters.imageTypeLimit = 5
        parameters.enableImageTypes = Self.mirrorImageTypes
        parameters.enableTotalRecordCount = false
        parameters.enableImages = true
        return parameters
    }

    func fetchSliceItems(_ parameters: Paths.GetItemsParameters) async -> [BaseItemDto]? {
        do {
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
            return result.items ?? []
        } catch {
            await onError(String(describing: error))
            return nil
        }
    }

}
