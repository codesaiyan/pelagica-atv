//
//  HomeModel+Fetching.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

extension HomeModel {

    func fetchRows(for section: HomeScreenSection, client: JellyfinClient) async -> [HomeRow] {
        switch section {
        case .continueWatching(let section):
            let items = await fetchContinueWatching(client: client, limit: section.limit.orDefaultLimit(20))
            return [HomeRow(
                title: section.title.orDefault(Strings.Home.continueWatching),
                items: items,
                kind: HomeSectionPolicy.rowKind(
                    for: .continueWatching(section),
                    calendar: .current
                ) ?? .poster(detailText: HomeRowText.defaultDetailText(calendar: .current))
            )]

        case .libraryRows:
            return await fetchLibraryRows(client: client)

        case .mediaBar:
            return []
        }
    }

    // MARK: - Fetching

    func fetchMediaBarItems(client: JellyfinClient) async -> [BaseItemDto] {
        guard let userID = appState?.currentUser?.id else { return [] }
        do {
            let result = try await client.send(Paths.userItems(userID: userID, parameters: .init(
                userID: userID,
                locationTypes: [.fileSystem],
                limit: Self.mediaBarLimit,
                isRecursive: true,
                fields: [.taglines, .genres],
                includeItemTypes: [.movie, .series],
                enableUserData: true,
                // The banner draws the backdrop and the logo, so their tags must come back with
                // the item. Without this the bar has a title and buttons but no picture.
                imageTypeLimit: 3,
                enableImageTypes: [.backdrop, .logo, .primary],
                enableTotalRecordCount: false,
                enableImages: true
            ))).value
            return result.items ?? []
        } catch {
            return []
        }
    }

    func fetchContinueWatching(client: JellyfinClient, limit: Int) async -> [BaseItemDto] {
        guard let userID = appState?.currentUser?.id else { return [] }
        async let resume: [BaseItemDto] = {
            do {
                // The Continue Watching card draws a backdrop only.
                let result = try await client.send(Paths.userResumeItems(userID: userID, parameters: .init(
                    userID: userID,
                    limit: limit,
                    fields: [.taglines, .genres],
                    enableUserData: true,
                    imageTypeLimit: 2,
                    enableImageTypes: [.backdrop, .logo],
                    includeItemTypes: [.movie, .episode],
                    enableTotalRecordCount: false
                ))).value
                return result.items ?? []
            } catch {
                return []
            }
        }()
        async let nextUp: [BaseItemDto] = fetchNextUpItems(client: client, userID: userID, limit: limit)

        let resumeItems = await resume
        let nextUpItems = await nextUp
        return ContinueWatchingMerge.merge(resume: resumeItems, nextUp: nextUpItems, limit: limit)
    }

    func fetchNextUpItems(client: JellyfinClient, userID: String, limit: Int) async -> [BaseItemDto] {
        do {
            // The Continue Watching card draws a backdrop only.
            let result = try await client.send(Paths.getNextUp(parameters: .init(
                userID: userID,
                limit: limit,
                fields: [.taglines, .genres],
                imageTypeLimit: 2,
                enableImageTypes: [.backdrop, .logo],
                enableUserData: true,
                enableTotalRecordCount: false
            ))).value
            return result.items ?? []
        } catch {
            return []
        }
    }

    /// Same count as the row shows. See All asks the server on its own.
    nonisolated static let rowLimit = 10
    static let mediaBarLimit = 10

    /// Libraries the user has left switched on for the home screen.
    func homeVisibleViews(client: JellyfinClient) async -> [BaseItemDto] {
        guard let appState else { return [] }
        let views = await appState.userViews(client: client) ?? []

        let hidden = await hiddenFromHomeLibraryIDs(client: client)
        return views.filter { view in
            guard let id = view.id else { return false }
            return !hidden.contains(id)
        }
    }

    /// Library IDs excluded from the home screen in the user's Jellyfin settings.
    func hiddenFromHomeLibraryIDs(client: JellyfinClient) async -> Set<String> {
        // One `getCurrentUser` per sign-in: the answer is kept in AppState, not asked for again.
        guard let appState else { return [] }
        let user: UserDto?
        if let known = appState.currentUser {
            user = known
        } else {
            user = await appState.ensureCurrentUser(client: client)
        }
        guard let configuration = user?.configuration else { return [] }
        // Only `myMediaExcludes` hides a library from Home. `latestItemsExcludes`
        // keeps a library out of Recently Added; its own row still belongs on Home.
        return Set(configuration.myMediaExcludes ?? [])
    }

    /// Loads Home library rows from the server on each launch.
    func loadLibraryRows(_ sections: [HomeScreenSection], client: JellyfinClient) async {
        guard let index = sections.firstIndex(where: { if case .libraryRows = $0 { return true }; return false }),
              index < slots.count else { return }
        let rows = await fetchLibraryRows(client: client)
        mergeRows(into: index, rows: rows)
    }

    /// One row per library, holding that library's own items in server order.
    func fetchLibraryRows(client: JellyfinClient) async -> [HomeRow] {
        guard let userID = appState?.currentUser?.id else { return [] }
        let views = await homeVisibleViews(client: client)

        let libraries = views.filter { view in
            guard let collectionType = view.collectionType, let id = view.id, let name = view.name else { return false }
            return HomeSectionPolicy.libraryItemTypes[collectionType] != nil && !id.isEmpty && !name.isEmpty
        }

        // Six at a time. A server with many libraries would otherwise start one request per
        // library at once, which a slow link or a rate limiter answers with timeouts.
        var rows = [HomeRow?](repeating: nil, count: libraries.count)
        var start = 0
        while start < libraries.count {
            let end = min(start + Self.rowConcurrency, libraries.count)
            let reachable = await loadLibraryRows(
                range: start..<end,
                libraries: libraries,
                userID: userID,
                client: client,
                into: &rows
            )
            start = end
            // The server stopped answering. The rest of the batches would only time out too.
            if !reachable {
                serverUnreachable = true
                break
            }
        }
        return rows.compactMap { $0 }
    }

    static let rowConcurrency = 6

    /// Returns false when the server stopped answering, so the caller stops asking.
    func loadLibraryRows(
        range: Range<Int>,
        libraries: [BaseItemDto],
        userID: String,
        client: JellyfinClient,
        into rows: inout [HomeRow?]
    ) async -> Bool {
        await withTaskGroup(of: (Int, HomeRow?, Bool).self) { group in
            for index in range {
                let library = libraries[index]
                group.addTask {
                    guard
                        let libraryID = library.id,
                        let name = library.name,
                        let collectionType = library.collectionType,
                        let types = HomeSectionPolicy.libraryItemTypes[collectionType]
                    else { return (index, nil, true) }

                    do {
                        // Read the library itself instead of its "latest" list, so the
                        // row holds the library's own items in the same order as See All.
                        let result = try await client.send(Paths.userItems(userID: userID, parameters:
                            Self.libraryRowParameters(
                                userID: userID,
                                libraryID: libraryID,
                                types: types
                            )
                        )).value
                        let items = result.items ?? []
                        guard !items.isEmpty else { return (index, nil, true) }
                        return (index, HomeRow(
                            title: name,
                            items: items,
                            kind: .poster(
                                detailText: HomeRowText.defaultDetailText(calendar: .current)
                            ),
                            libraryID: libraryID,
                            collectionType: collectionType
                        ), true)
                    } catch {
                        // A transport error means the server is gone; an API error is about this
                        // one request and the others are still worth sending.
                        let transport = error is URLError
                            || error is CancellationError
                        return (index, nil, !transport)
                    }
                }
            }

            var reachable = true
            for await (index, row, succeeded) in group {
                rows[index] = row
                if !succeeded { reachable = false }
            }
            return reachable
        }
    }

    private nonisolated static func libraryRowParameters(
        userID: String,
        libraryID: String,
        types: [BaseItemKind]
    ) -> Paths.GetItemsParameters {
        var parameters = Paths.GetItemsParameters(
            userID: userID,
            limit: rowLimit + 1,
            isRecursive: true,
            parentID: libraryID,
            includeItemTypes: types,
            enableUserData: true,
            imageTypeLimit: 3,
            enableImageTypes: [.primary, .backdrop, .logo],
            enableTotalRecordCount: false,
            enableImages: true
        )
        // Hero rows need taglines and genres; cards need primary art.
        parameters.fields = [.taglines, .genres]
        return parameters
    }

}
