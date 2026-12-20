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
                kind: Self.kind(for: .continueWatching(section)) ?? .poster(detailText: Self.defaultDetailText)
            )]

        case .libraryRows:
            return await fetchLibraryRows(client: client)

        case .mediaBar:
            return []
        }
    }

    /// The row style a section draws. The shelf cache rebuilds a stored row with the same style.
    nonisolated static func kind(for section: HomeScreenSection) -> HomeRowKind? {
        switch section {
        case .continueWatching(let section):
            return .continueStyle(titleLine: section.titleLine, detailLines: section.detailLine)
        case .libraryRows:
            return .poster(detailText: defaultDetailText)
        case .mediaBar:
            return nil
        }
    }

    // MARK: - Fetching

    static let supportedLibraryCollectionTypes: Set<CollectionType> = [.movies, .tvshows, .boxsets]

    func fetchMediaBarItems(client: JellyfinClient) async -> [BaseItemDto] {
        guard let userID = appState?.currentUser?.id else { return [] }
        do {
            let result = try await client.send(Paths.getItems(parameters: .init(
                userID: userID,
                locationTypes: [.fileSystem],
                limit: Self.mediaBarLimit,
                isRecursive: true,
                fields: [.overview, .genres],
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
                let result = try await client.send(Paths.getResumeItems(parameters: .init(
                    userID: userID,
                    limit: limit,
                    enableUserData: true,
                    imageTypeLimit: 1,
                    enableImageTypes: [.backdrop],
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
                imageTypeLimit: 1,
                enableImageTypes: [.backdrop],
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

    nonisolated static let libraryItemTypes: [CollectionType: [BaseItemKind]] = [
        .movies: [.movie],
        .tvshows: [.series],
        .boxsets: [.boxSet]
    ]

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

    /// One row per library, holding that library's own items, newest first.
    func fetchLibraryRows(client: JellyfinClient) async -> [HomeRow] {
        guard let userID = appState?.currentUser?.id else { return [] }
        let views = await homeVisibleViews(client: client)

        let libraries = views.filter { view in
            guard let collectionType = view.collectionType, let id = view.id, let name = view.name else { return false }
            return Self.libraryItemTypes[collectionType] != nil && !id.isEmpty && !name.isEmpty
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
                        let types = Self.libraryItemTypes[collectionType]
                    else { return (index, nil, true) }

                    do {
                        // Read the library itself instead of its "latest" list, so the
                        // row holds the library's own items, newest first.
                        let result = try await client.send(Paths.getItems(parameters: .init(
                            userID: userID,
                            limit: Self.rowLimit + 1,
                            isRecursive: true,
                            sortOrder: [.descending],
                            parentID: libraryID,
                            includeItemTypes: types,
                            sortBy: [.dateCreated],
                            enableUserData: true,
                            imageTypeLimit: 1,
                            enableImageTypes: [.primary],
                            enableTotalRecordCount: false,
                            enableImages: true
                        ))).value
                        let items = result.items ?? []
                        guard !items.isEmpty else { return (index, nil, true) }
                        return (index, HomeRow(
                            title: name,
                            items: items,
                            kind: .poster(detailText: Self.defaultDetailText),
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

    nonisolated static func skeletonKind(for section: HomeScreenSection) -> HomeSlot.SkeletonKind {
        switch section {
        case .continueWatching:
            return .landscape
        case .mediaBar, .libraryRows:
            return .poster
        }
    }

    nonisolated static func placeholderTitle(for section: HomeScreenSection) -> String? {
        switch section {
        case .continueWatching(let section):
            return section.title.orDefault(Strings.Home.continueWatching)
        case .mediaBar, .libraryRows:
            return nil
        }
    }

    // MARK: - Text formatting

    nonisolated static func defaultDetailText(_ item: BaseItemDto) -> String {
        item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
    }

    nonisolated static func titleLineText(for item: BaseItemDto, titleLine: ContinueWatchingTitleLine?) -> String {
        let fallbackName = item.name ?? item.seriesName ?? Strings.Common.noTitle
        switch titleLine ?? .itemTitleWithEpisodeInfo {
        case .itemTitle:
            return item.name ?? Strings.Common.noTitle
        case .parentTitle:
            return item.seriesName ?? item.name ?? Strings.Common.noTitle
        case .itemTitleWithEpisodeInfo:
            if item.seriesID != nil, let season = item.parentIndexNumber, let episode = item.indexNumber {
                return "S\(season):E\(episode) - \(fallbackName)"
            }
            return fallbackName
        }
    }

    private nonisolated static func detailLines(
        _ lines: [ContinueWatchingDetailLine]?
    ) -> [ContinueWatchingDetailLine] {
        guard let lines, !lines.isEmpty else { return [.timeRemaining] }
        return lines
    }

    nonisolated static func detailLineText(
        for item: BaseItemDto,
        lines: [ContinueWatchingDetailLine]?
    ) -> String {
        let lines = Self.detailLines(lines)
        let parts: [String] = lines.compactMap { line in
            switch line {
            case .progressPercentage:
                guard let runtime = item.runTimeTicks, runtime > 0 else { return nil }
                let watched = item.userData?.playbackPositionTicks ?? 0
                return Strings.Home.progressWatched(Int(Double(watched) / Double(runtime) * 100))
            case .timeRemaining:
                guard let runtime = item.runTimeTicks, runtime > 0 else { return nil }
                let watched = item.userData?.playbackPositionTicks ?? 0
                return Strings.Home.timeRemaining(readableTime(ticks: max(runtime - watched, 0)))
            case .endsAt:
                guard let runtime = item.runTimeTicks, runtime > 0 else { return nil }
                let watched = item.userData?.playbackPositionTicks ?? 0
                let remainingSeconds = Double(max(runtime - watched, 0)) / 10_000_000
                let endsAt = Date().addingTimeInterval(remainingSeconds)
                return Strings.Common.endsAt(endsAt.formatted(date: .omitted, time: .shortened))
            case .episodeInfo:
                guard let season = item.parentIndexNumber, let episode = item.indexNumber else { return nil }
                return "S\(season):E\(episode)"
            case .parentTitle:
                return item.seriesName
            case .none:
                return nil
            }
        }
        return parts.joined(separator: " • ")
    }

    nonisolated static func readableTime(ticks: Int) -> String {
        let totalMinutes = ticks / 10_000_000 / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

}
