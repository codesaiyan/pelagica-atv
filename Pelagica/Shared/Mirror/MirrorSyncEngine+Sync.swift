//
//  MirrorSyncEngine+Sync.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

extension MirrorSyncEngine {
    func runWarmSync(now: TimeInterval) async -> Bool {
        let connected = await isSocketConnected()
        // Connected catch-up runs when start or reconnect clears the stamp. Disconnected uses
        // the normal polling cooldowns.
        if await shouldSyncWarm(
            "last_progress_sync", connected: connected, interval: Self.progressCooldown, now: now
        ) {
            await syncProgress()
        }
        var views = await loadViewsForSync(now: now, connected: connected)
        if views == nil {
            views = await database.views()
        }
        let deltaCooldown = connected ? Self.connectedDeltaCooldown : Self.deltaCooldown
        if !(await recent("last_delta_sync", within: deltaCooldown, now: now)) {
            await syncDelta()
        }
        guard await reconcileLibrariesIfNeeded(
            views ?? [], now: now, connected: connected
        ) else { return false }
        if await shouldSyncWarm(
            "last_favorites_sync", connected: connected, interval: Self.favoritesCooldown, now: now
        ) {
            await syncFavorites()
        }
        if await shouldSyncWarm(
            "last_user_state_sync", connected: connected,
            interval: Self.userStateCooldown, now: now
        ) {
            await refreshUserState()
        }
        await database.ensureDeferredIndexes()
        return false
    }

    func reconcileLibrariesIfNeeded(
        _ views: [MirrorView],
        now: TimeInterval,
        connected: Bool = false
    ) async -> Bool {
        let cooldown = connected ? Self.connectedReconcileCooldown : Self.reconcileCooldown
        if await recent("last_reconcile_sync", within: cooldown, now: now) {
            return true
        }
        let hadPrevious = await database.meta("last_reconcile_sync") != nil
        let supported = views.filter(\.isSupportedLibrary)
        let toCheck: [MirrorView]
        if connected && hadPrevious {
            toCheck = await rotatedReconcileViews(supported)
        } else {
            toCheck = supported
        }
        for view in toCheck {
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

    /// Returns one supported library per safety pass, in rotation.
    private func rotatedReconcileViews(_ views: [MirrorView]) async -> [MirrorView] {
        guard !views.isEmpty else { return [] }
        let raw = await database.meta("reconcile_cursor").flatMap(Int.init) ?? 0
        let index = max(0, raw) % views.count
        await database.setMeta("reconcile_cursor", String((index + 1) % views.count))
        return [views[index]]
    }

    func loadViewsForSync(now: TimeInterval, connected: Bool = false) async -> [MirrorView]? {
        if connected {
            if await database.meta("last_views_sync") != nil {
                return await database.views()
            }
        } else if await recent("last_views_sync", within: Self.viewsCooldown, now: now) {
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

    func storeSlicePage(
        _ items: [BaseItemDto],
        viewID: String,
        setup: LibrarySliceSetup,
        fetchStartedAt: Date
    ) async -> Bool {
        let encoder = MirrorJSON.makeEncoder()
        let records = items.compactMap { item in
            let flatten = item.type == setup.rootKind ? viewID : nil
            return MirrorItemRecord(
                dto: item, libraryID: viewID, flattenParentTo: flatten, encoder: encoder
            )
        }
        guard await database.upsert(records, fetchStartedAt: fetchStartedAt) else { return false }
        return await database.addSeenIDs(libraryID: viewID, itemIDs: records.map(\.id))
    }

    func finishLibrarySlice(_ setup: LibrarySliceSetup, viewID: String) async {
        let seen = await database.seenIDs(libraryID: viewID)
        _ = await database.pruneLibrary(
            libraryID: viewID,
            keeping: seen,
            sinceRowID: setup.sinceRowID,
            itemTypes: setup.kinds.map(\.rawValue)
        )
        await database.clearSeenIDs(libraryID: viewID)
        await database.setMeta(setup.cursorKey, "0")
        let stamp = String(Date().timeIntervalSince1970)
        if setup.collection == .tvshows && setup.phase == "detail" {
            await database.setMeta("library_detail_synced_\(viewID)", stamp)
        } else {
            await database.setMeta("library_synced_\(viewID)", stamp)
        }
    }

    /// Syncs one missing box-set membership per slice. Returns true when all are done.
    func syncNextBoxSetMembership(viewID: String) async -> Bool {
        let ids = await database.boxSetIDs(libraryID: viewID)
        for id in ids {
            guard await database.meta("boxset_synced_\(id)") == nil else { continue }
            await syncBoxSetMembership(boxSetID: id)
            break
        }
        for id in ids {
            guard await database.meta("boxset_synced_\(id)") != nil else { return false }
        }
        return true
    }

    /// Refreshes Resume and Next Up. Used after a watch-state change.
    @concurrent func refreshProgress() async {
        guard await waitWhilePlaying() else { return }
        await syncProgress()
    }

    func syncProgress() async {
        let resumeOK = await syncResume()
        let nextUpOK = await syncNextUp()
        if resumeOK && nextUpOK {
            await database.setMeta("last_progress_sync", String(Date().timeIntervalSince1970))
        }
    }

    func fetchViews() async -> [MirrorView]? {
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

    /// Walks one library until a page is short, then prunes only after the full walk.
    func syncLibrary(view: MirrorView) async -> Bool {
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
            let parameters = libraryPageParameters(for: view, kinds: kinds, startIndex: startIndex)

            let result: BaseItemDtoQueryResult
            do {
                result = try await client.send(Paths.getItems(parameters: parameters)).value
            } catch {
                await onError(String(describing: error))
                return false
            }
            guard !Task.isCancelled else { return false }
            let items = result.items ?? []
            let encoder = MirrorJSON.makeEncoder()
            let records = items.compactMap { item in
                let flatten = item.type == rootKind ? view.id : nil
                return MirrorItemRecord(
                    dto: item, libraryID: view.id, flattenParentTo: flatten, encoder: encoder
                )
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

    func libraryPageParameters(
        for view: MirrorView,
        kinds: [BaseItemKind],
        startIndex: Int
    ) -> Paths.GetItemsParameters {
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
        return parameters
    }

    func reconcileLibrary(view: MirrorView) async -> Bool {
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
            let local = await database.libraryStats(libraryID: view.id, itemTypes: kinds.map(\.rawValue))
            if serverCount != local.count { return false }
            let serverNewest = result.items?.first?.dateCreated?.timeIntervalSince1970
            switch (serverNewest, local.newest) {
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

    func syncFavorites() async {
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
                let encoder = MirrorJSON.makeEncoder()
                let records = items.compactMap { MirrorItemRecord(dto: $0, encoder: encoder) }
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

    func syncDelta() async {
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
                guard let didChange = await database.upsertChanges(
                    records, fetchStartedAt: passStartedAt
                ) else { return }
                if didChange { changed = true }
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

}
