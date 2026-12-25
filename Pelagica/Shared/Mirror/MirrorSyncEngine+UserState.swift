//
//  MirrorSyncEngine+UserState.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

extension MirrorSyncEngine {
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
        let local = await database.localLeafState()
        let pending = await database.pendingLocalWriteIDs()
        guard let serverPlayed = await fetchPlayedLeafIDs(local: local) else { return }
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
        } else if let fetched = await fetchUserStateDTOs(ids: Array(fetchIDs)) {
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

    /// True when the newest-played probe matches the local leaf state.
    static func playedStateMatches(
        localCount: Int,
        localLatestPlayed: TimeInterval?,
        serverCount: Int,
        serverLatestPlayed: Date?
    ) -> Bool {
        guard localCount == serverCount else { return false }
        let serverLatest = serverLatestPlayed?.timeIntervalSince1970
        switch (localLatestPlayed, serverLatest) {
        case (nil, nil):
            return true
        case let (local?, server?):
            return abs(local - server) < 1
        default:
            return false
        }
    }

    private func fetchPlayedLeafIDs(local: MirrorLocalLeafState) async -> Set<String>? {
        guard let probe = await fetchPlayedProbe() else { return nil }
        if let total = probe.total,
           Self.playedStateMatches(
               localCount: local.played.count,
               localLatestPlayed: local.latestPlayed,
               serverCount: total,
               serverLatestPlayed: probe.latestPlayed
           ) {
            return local.played
        }
        return await fetchPlayedLeafPages()
    }

    /// One-item played probe. AIOMetadata returns the newest played item first plus the total count,
    /// so a matching count and latest watch date avoid paging the whole history.
    private func fetchPlayedProbe() async -> (total: Int?, latestPlayed: Date?)? {
        var parameters = Paths.GetItemsParameters(userID: userID, startIndex: 0, limit: 1)
        parameters.isRecursive = true
        parameters.includeItemTypes = [.movie, .episode]
        parameters.isPlayed = true
        parameters.enableImages = false
        parameters.enableUserData = true
        parameters.enableTotalRecordCount = true
        do {
            let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
            return (result.totalRecordCount, result.items?.first?.userData?.lastPlayedDate)
        } catch {
            await onError(String(describing: error))
            return nil
        }
    }

    private func fetchPlayedLeafPages() async -> Set<String>? {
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
                let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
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
            let result = try await client.send(Paths.userResumeItems(userID: userID, parameters: .init(
                userID: userID,
                limit: Self.progressLimit,
                fields: Self.mirrorFields,
                enableUserData: true,
                imageTypeLimit: 2,
                enableImageTypes: [.backdrop, .logo],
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

    /// Drift rows only update stored user data, so skip fields and images.
    private func fetchUserStateDTOs(ids: [String]) async -> [BaseItemDto]? {
        guard !ids.isEmpty else { return [] }
        var dtos: [BaseItemDto] = []
        for start in stride(from: 0, to: ids.count, by: 200) {
            guard !Task.isCancelled, await waitWhilePlaying() else { return nil }
            let chunk = Array(ids[start..<min(start + 200, ids.count)])
            var parameters = Paths.GetItemsParameters(userID: userID, startIndex: 0, limit: chunk.count)
            parameters.ids = chunk
            parameters.enableImages = false
            parameters.enableUserData = true
            parameters.enableTotalRecordCount = false
            do {
                let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
                dtos.append(contentsOf: result.items ?? [])
            } catch {
                await onError(String(describing: error))
                return nil
            }
        }
        return dtos
    }

    func fetchDTOs(ids: [String]) async -> [BaseItemDto]? {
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
                let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
                dtos.append(contentsOf: result.items ?? [])
            } catch {
                await onError(String(describing: error))
                return nil
            }
        }
        return dtos
    }

    /// Resolves each live item's owning library from mirror ancestors, then probes libraries.
    func recordsForLive(_ items: [BaseItemDto]) async -> [MirrorItemRecord] {
        guard !items.isEmpty else { return [] }
        let views = await database.views()
        let collectionByView = collectionMap(from: views)
        let candidates = candidateLibraryIDs(from: items)
        let knownLibraries = await database.libraryIDs(for: Array(candidates))
        let resolved = resolveLibrariesForItems(
            items,
            knownLibraries: knownLibraries,
            collectionByView: collectionByView
        )
        let probed = await probeUnresolvedLibraries(items: items, views: views, resolved: resolved)
        let encoder = MirrorJSON.makeEncoder()
        return items.compactMap {
            makeLiveRecord(
                for: $0, resolved: probed, collectionByView: collectionByView, encoder: encoder
            )
        }
    }

    private func collectionMap(from views: [MirrorView]) -> [String: CollectionType] {
        var collectionByView: [String: CollectionType] = [:]
        for view in views {
            if let collection = view.collection {
                collectionByView[view.id] = collection
            }
        }
        return collectionByView
    }

    private func candidateLibraryIDs(from items: [BaseItemDto]) -> Set<String> {
        var candidates = Set<String>()
        for item in items {
            for id in [item.id, item.parentID, item.seriesID, item.seasonID].compactMap({ $0 }) where !id.isEmpty {
                candidates.insert(id)
            }
        }
        return candidates
    }

    private func resolveLibrariesForItems(
        _ items: [BaseItemDto],
        knownLibraries: [String: String],
        collectionByView: [String: CollectionType]
    ) -> [String: String?] {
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
        return resolved
    }

    private func probeUnresolvedLibraries(
        items: [BaseItemDto],
        views: [MirrorView],
        resolved initialResolved: [String: String?]
    ) async -> [String: String?] {
        var resolved = initialResolved
        var unresolvedIDs = items.compactMap { item -> String? in
            guard let id = item.id else { return nil }
            let library: String? = resolved[id] ?? nil
            return library == nil ? id : nil
        }
        guard !unresolvedIDs.isEmpty else { return resolved }
        for view in views where view.isSupportedLibrary {
            guard !unresolvedIDs.isEmpty else { break }
            let allIDs = unresolvedIDs
            for start in stride(from: 0, to: allIDs.count, by: 200) {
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
                if let result = try? await client.send(Paths.userItems(userID: userID, parameters: parameters)).value {
                    let foundIDs = Set((result.items ?? []).compactMap(\.id))
                    for id in foundIDs where resolved[id] != nil {
                        resolved[id] = view.id
                    }
                    unresolvedIDs.removeAll { foundIDs.contains($0) }
                }
            }
        }
        return resolved
    }

    private func makeLiveRecord(
        for item: BaseItemDto,
        resolved: [String: String?],
        collectionByView: [String: CollectionType],
        encoder: JSONEncoder
    ) -> MirrorItemRecord? {
        guard let id = item.id else { return nil }
        let library: String? = resolved[id] ?? nil
        var flattenParent: String?
        if let library, let collection = collectionByView[library],
           let root = Self.rootKind(for: collection), item.type == root {
            flattenParent = library
        }
        return MirrorItemRecord(
            dto: item, libraryID: library, flattenParentTo: flattenParent, encoder: encoder
        )
    }

}
