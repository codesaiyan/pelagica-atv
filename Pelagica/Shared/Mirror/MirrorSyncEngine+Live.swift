//
//  MirrorSyncEngine+Live.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

extension MirrorSyncEngine {
    func syncResume() async -> Bool {
        let startedAt = Date()
        do {
            let result = try await client.send(Paths.userResumeItems(userID: userID, parameters: .init(
                userID: userID,
                limit: Self.progressLimit,
                fields: Self.mirrorFields,
                enableUserData: true,
                imageTypeLimit: 2,
                enableImageTypes: [.backdrop, .logo],
                includeItemTypes: [.movie, .episode],
                enableTotalRecordCount: false
            ))).value
            let encoder = MirrorJSON.makeEncoder()
            let records = (result.items ?? []).enumerated().compactMap { index, item in
                MirrorItemRecord(dto: item, resumeRank: index, encoder: encoder)
            }
            return await database.replaceResume(records, fetchStartedAt: startedAt)
        } catch {
            await onError(String(describing: error))
            return false
        }
    }

    func syncNextUp() async -> Bool {
        let startedAt = Date()
        do {
            let result = try await client.send(Paths.getNextUp(parameters: .init(
                userID: userID,
                limit: Self.progressLimit,
                fields: Self.mirrorFields,
                imageTypeLimit: 2,
                enableImageTypes: [.backdrop, .logo],
                enableUserData: true,
                enableTotalRecordCount: false
            ))).value
            let encoder = MirrorJSON.makeEncoder()
            let records = (result.items ?? []).enumerated().compactMap { index, item in
                MirrorItemRecord(dto: item, nextUpRank: index, encoder: encoder)
            }
            return await database.replaceNextUp(records, fetchStartedAt: startedAt)
        } catch {
            await onError(String(describing: error))
            return false
        }
    }

    // MARK: - WebSocket deltas

    @concurrent func applyLibraryChanged(added: [String], updated: [String], removed: [String]) async {
        guard !added.isEmpty || !updated.isEmpty || !removed.isEmpty else { return }
        guard await waitWhilePlaying() else { return }
        let changed = Set(added).union(updated).sorted()
        let result = await applyLibraryChangedIDs(changed)
        guard !Task.isCancelled else { return }
        var changedAnything = result.changed
        if !removed.isEmpty {
            let removedIDs = await database.removeItems(ids: removed)
            if !removedIDs.isEmpty { changedAnything = true }
        }
        for boxSetID in result.boxSetIDs {
            await syncBoxSetMembership(boxSetID: boxSetID)
        }
        if changedAnything {
            await onNextUpRefresh()
        }
    }

    private func applyLibraryChangedIDs(_ changed: [String]) async -> (changed: Bool, boxSetIDs: Set<String>) {
        var changedAnything = false
        var boxSetIDs = Set<String>()
        for start in stride(from: 0, to: changed.count, by: 200) {
            guard !Task.isCancelled, await waitWhilePlaying() else { break }
            let chunk = Array(changed[start..<min(start + 200, changed.count)])
            let fetchStartedAt = Date()
            guard let items = await fetchDTOs(ids: chunk) else { continue }
            for item in items where item.type == .boxSet {
                if let id = item.id { boxSetIDs.insert(id) }
            }
            let records = await recordsForLive(items)
            let didChange = await database.upsertChanges(records, fetchStartedAt: fetchStartedAt) ?? false
            if didChange { changedAnything = true }
        }
        return (changedAnything, boxSetIDs)
    }

    // MARK: - Box-set membership

    func syncBoxSetsMembership(viewID: String) async {
        let ids = await database.boxSetIDs(libraryID: viewID)
        for id in ids {
            guard !Task.isCancelled else { return }
            await syncBoxSetMembership(boxSetID: id)
        }
    }

    private struct BoxSetPage {
        let items: [BaseItemDto]
        let total: Int?
    }

    func syncBoxSetMembership(boxSetID: String) async {
        var startIndex = 0
        var members: [(String, Int)] = []
        var pages = 0
        var complete = false
        while pages < 100 {
            guard !Task.isCancelled, await waitWhilePlaying() else { return }
            guard let page = await fetchBoxSetPage(boxSetID: boxSetID, startIndex: startIndex) else { return }
            appendMembers(from: page.items, to: &members)
            startIndex += page.items.count
            pages += 1
            if let total = page.total {
                if startIndex >= total {
                    complete = true
                    break
                }
                if page.items.isEmpty { return }
            } else if page.items.count < Self.pageSize {
                complete = true
                break
            }
        }
        guard complete else { return }
        _ = await database.setCollectionMembers(collectionID: boxSetID, members: members)
    }

    private func fetchBoxSetPage(boxSetID: String, startIndex: Int) async -> BoxSetPage? {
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
            let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
            let items = result.items ?? []
            let encoder = MirrorJSON.makeEncoder()
            let records = items.compactMap {
                MirrorItemRecord(dto: $0, libraryID: nil, encoder: encoder)
            }
            guard await database.upsert(records, fetchStartedAt: fetchStartedAt) else { return nil }
            return BoxSetPage(items: items, total: result.totalRecordCount)
        } catch {
            await onError(String(describing: error))
            return nil
        }
    }

    private func appendMembers(from items: [BaseItemDto], to members: inout [(String, Int)]) {
        for item in items {
            if let id = item.id {
                members.append((id, members.count))
            }
        }
    }

    // MARK: - Helpers

    func waitWhilePlaying() async -> Bool {
        while await isPlaying() {
            if Task.isCancelled { return false }
            try? await clock.sleep(for: .milliseconds(500))
        }
        return !Task.isCancelled
    }

    static func itemKinds(for collection: CollectionType) -> [BaseItemKind] {
        switch collection {
        case .movies: [.movie]
        case .tvshows: [.series, .season, .episode]
        case .boxsets: [.boxSet]
        default: []
        }
    }

    static func rootKind(for collection: CollectionType) -> BaseItemKind? {
        switch collection {
        case .movies: .movie
        case .tvshows: .series
        case .boxsets: .boxSet
        default: nil
        }
    }
}
