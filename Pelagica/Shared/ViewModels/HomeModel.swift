//
//  HomeModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI

@MainActor
final class HomeModel: ObservableObject {
    @Published private(set) var slots: [HomeSlot] = []
    @Published private(set) var isLoadingConfig = true
    @Published private(set) var mediaBarItems: [BaseItemDto] = []
    @Published private(set) var mediaBarShowFavoriteButton = false
    @Published private(set) var hasMediaBarSection = false
    /// Set when a row request fails at the transport level, so the rest are not sent to a server
    /// that is not answering.
    @Published private(set) var serverUnreachable = false

    private var appState: AppState?
    /// The tab keeps this model alive, so a return to Home refreshes the progress rows only.
    private var hasLoaded = false

    func bind(appState: AppState) {
        self.appState = appState
    }

    // MARK: - Loading

    func loadHome() async {
        guard let client = appState?.client else {
            isLoadingConfig = false
            return
        }

        guard !hasLoaded else {
            await refreshProgressRows()
            return
        }
        hasLoaded = true

        let allSections = HomeLayout.sections

        let mediaBarSection = allSections.compactMap { section -> MediaBarSection? in
            guard case .mediaBar(let mediaBar) = section else { return nil }
            return mediaBar
        }.first
        hasMediaBarSection = mediaBarSection != nil
        mediaBarShowFavoriteButton = mediaBarSection?.showFavoriteButton ?? false

        let sections = allSections.filter { section in
            if case .mediaBar = section { return false }
            return true
        }

        slots = sections.map { HomeSlot(skeletonKind: Self.skeletonKind(for: $0), title: Self.placeholderTitle(for: $0)) }
        isLoadingConfig = false
        appState?.mirror.refresh()
        await appState?.mirror.waitForDatabase()
        if await applyMirrorHome(sections) {
            if mediaBarSection != nil {
                let items = await fetchMediaBarItems(client: client)
                mediaBarItems = items
                if items.isEmpty { hasMediaBarSection = false }
            }
            return
        }
        await applyCachedShelf(sections)

        enum LoadResult {
            case rows(index: Int, [HomeRow])
            case mediaBar([BaseItemDto])
        }

        await withTaskGroup(of: LoadResult.self) { group in
            if mediaBarSection != nil {
                group.addTask {
                    .mediaBar(await self.fetchMediaBarItems(client: client))
                }
            }

            for (index, section) in sections.enumerated() {
                group.addTask {
                    .rows(index: index, await self.fetchRows(for: section, client: client))
                }
            }

            for await result in group {
                switch result {
                case .rows(let index, let rows):
                    slots[index] = HomeSlot(rows: rows, isLoading: false)
                case .mediaBar(let items):
                    mediaBarItems = items
                    // Empty result doesn't leave media bar loading forever
                    if items.isEmpty { hasMediaBarSection = false }
                }
            }
        }

        saveShelf(sections)
    }

    // MARK: - Mirror

    private static var contentSections: [HomeScreenSection] {
        HomeLayout.sections.filter { section in
            if case .mediaBar = section { return false }
            return true
        }
    }

    private static var continueLimit: Int {
        for section in HomeLayout.sections {
            if case .continueWatching(let config) = section {
                return config.limit.orDefaultLimit(20)
            }
        }
        return 20
    }

    /// Draws the local mirror when it has data. Returns false until the first sync produces rows.
    private func applyMirrorHome(_ sections: [HomeScreenSection]) async -> Bool {
        guard let mirror = appState?.mirror, await mirror.isReady(),
              let snapshot = await mirror.homeSnapshot(continueLimit: Self.continueLimit) else { return false }
        applyMirrorSnapshot(snapshot, sections: sections)
        return true
    }

    /// Called when a background mirror sync commits new rows.
    func mirrorDidUpdate() async {
        guard let mirror = appState?.mirror, await mirror.isReady(),
              let snapshot = await mirror.homeSnapshot(continueLimit: Self.continueLimit) else { return }
        applyMirrorSnapshot(snapshot, sections: Self.contentSections)
    }

    private func applyMirrorSnapshot(_ snapshot: MirrorHomeSnapshot, sections: [HomeScreenSection]) {
        for (index, section) in sections.enumerated() where index < slots.count {
            switch section {
            case .continueWatching(let config):
                let row = HomeRow(
                    title: config.title.orDefault(Strings.Home.continueWatching),
                    items: snapshot.continueWatching,
                    kind: Self.kind(for: .continueWatching(config)) ?? .poster(detailText: Self.defaultDetailText)
                )
                mergeRows(into: index, rows: [row])
            case .libraryRows:
                let rows = snapshot.libraryRows.map { row in
                    HomeRow(
                        title: row.view.name,
                        items: row.items,
                        kind: .poster(detailText: Self.defaultDetailText),
                        libraryID: row.view.id,
                        collectionType: row.view.collection
                    )
                }
                mergeRows(into: index, rows: rows)
            case .mediaBar:
                break
            }
        }
    }

    private func applyContinueWatching(_ snapshot: MirrorHomeSnapshot, sections: [HomeScreenSection]) {
        guard let index = sections.firstIndex(where: { if case .continueWatching = $0 { return true }; return false }),
              case .continueWatching(let config) = sections[index], index < slots.count else { return }
        let row = HomeRow(
            title: config.title.orDefault(Strings.Home.continueWatching),
            items: snapshot.continueWatching,
            kind: Self.kind(for: .continueWatching(config)) ?? .poster(detailText: Self.defaultDetailText)
        )
        mergeRows(into: index, rows: [row])
    }

    /// Replaces rows by stable row id, so a refresh keeps the same slot and row identity.
    private func mergeRows(into index: Int, rows newRows: [HomeRow]) {
        guard index < slots.count else { return }
        var rows = slots[index].rows
        for newRow in newRows {
            if let existing = rows.firstIndex(where: { $0.id == newRow.id }) {
                rows[existing] = newRow
            } else {
                rows.append(newRow)
            }
        }
        let ids = Set(newRows.map(\.id))
        rows.removeAll { !ids.contains($0.id) }
        slots[index].rows = rows
        slots[index].isLoading = false
    }

    // MARK: - Shelf cache

    private var shelfIdentity: (server: String, user: String)? {
        guard let url = appState?.activeProfile?.serverURL, let user = appState?.currentUser?.id else { return nil }
        return (url.absoluteString, user)
    }

    /// Draws the rows of the last visit until the server answers. A slot the network has already
    /// filled is left alone.
    private func applyCachedShelf(_ sections: [HomeScreenSection]) async {
        guard let identity = shelfIdentity else { return }
        var grouped: [Int: [HomeRow]] = [:]
        for cached in await ShelfCache.loadAsync(server: identity.server, user: identity.user)
        where cached.index < sections.count {
            guard let kind = Self.kind(for: sections[cached.index]) else { continue }
            grouped[cached.index, default: []].append(HomeRow(
                title: cached.title,
                items: cached.items,
                kind: kind,
                libraryID: cached.libraryID,
                collectionType: cached.collectionType
            ))
        }
        for (index, rows) in grouped where index < slots.count && slots[index].rows.isEmpty {
            slots[index] = HomeSlot(rows: rows, isLoading: false)
        }
    }

    private func saveShelf(_ sections: [HomeScreenSection]) {
        guard let identity = shelfIdentity else { return }
        var rows: [CachedHomeRow] = []
        for (index, slot) in slots.enumerated() where index < sections.count {
            for row in slot.rows {
                rows.append(CachedHomeRow(
                    index: index,
                    title: row.title,
                    items: row.items,
                    libraryID: row.libraryID,
                    collectionType: row.collectionType
                ))
            }
        }
        ShelfCache.save(rows, server: identity.server, user: identity.user)
    }

    func refreshProgressRows() async {
        guard let client = appState?.client, !isLoadingConfig else { return }
        // The player writes its own progress; refetching now only repeats that work.
        guard appState?.remoteControl.isPlaying != true else { return }
        await appState?.mirror.waitForDatabase()

        let sections = Self.contentSections
        guard sections.count == slots.count else { return }

        if let mirror = appState?.mirror, await mirror.isReady(),
           let snapshot = await mirror.homeSnapshot(continueLimit: Self.continueLimit) {
            applyContinueWatching(snapshot, sections: sections)
            return
        }

        await withTaskGroup(of: (Int, [HomeRow]).self) { group in
            for (index, section) in sections.enumerated() where Self.showsProgress(section) {
                group.addTask {
                    (index, await self.fetchRows(for: section, client: client))
                }
            }

            for await (index, rows) in group where index < slots.count {
                mergeRows(into: index, rows: rows)
            }
        }

        saveShelf(sections)
    }

    nonisolated private static func showsProgress(_ section: HomeScreenSection) -> Bool {
        switch section {
        case .continueWatching:
            return true
        default:
            return false
        }
    }

    private func fetchRows(for section: HomeScreenSection, client: JellyfinClient) async -> [HomeRow] {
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
    nonisolated private static func kind(for section: HomeScreenSection) -> HomeRowKind? {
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

    private static let supportedLibraryCollectionTypes: Set<CollectionType> = [.movies, .tvshows, .boxsets]

    private func fetchMediaBarItems(client: JellyfinClient) async -> [BaseItemDto] {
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

    private func fetchContinueWatching(client: JellyfinClient, limit: Int) async -> [BaseItemDto] {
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

        var seen = Set<String>()
        let merged = (await resume + (await nextUp)).filter { item in
            guard let id = item.id, !seen.contains(id) else { return false }
            seen.insert(id)
            return true
        }

        let sorted = merged.sorted { lhs, rhs in
            Self.recencyDate(for: lhs) > Self.recencyDate(for: rhs)
        }
        return Array(sorted.prefix(limit))
    }

    private func fetchNextUpItems(client: JellyfinClient, userID: String, limit: Int) async -> [BaseItemDto] {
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
    nonisolated private static let rowLimit = 10
    private static let mediaBarLimit = 10

    nonisolated private static let libraryItemTypes: [CollectionType: [BaseItemKind]] = [
        .movies: [.movie],
        .tvshows: [.series],
        .boxsets: [.boxSet],
    ]

    /// Libraries the user has left switched on for the home screen.
    private func homeVisibleViews(client: JellyfinClient) async -> [BaseItemDto] {
        guard let appState else { return [] }
        let views = await appState.userViews(client: client) ?? []

        let hidden = await hiddenFromHomeLibraryIDs(client: client)
        return views.filter { view in
            guard let id = view.id else { return false }
            return !hidden.contains(id)
        }
    }

    /// Library IDs excluded from the home screen in the user's Jellyfin settings.
    private func hiddenFromHomeLibraryIDs(client: JellyfinClient) async -> Set<String> {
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
    private func fetchLibraryRows(client: JellyfinClient) async -> [HomeRow] {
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
            let reachable = await loadLibraryRows(from: start, to: end, libraries: libraries, userID: userID, client: client, into: &rows)
            start = end
            // The server stopped answering. The rest of the batches would only time out too.
            if !reachable {
                serverUnreachable = true
                break
            }
        }
        return rows.compactMap { $0 }
    }

    private static let rowConcurrency = 6

    /// Returns false when the server stopped answering, so the caller stops asking.
    private func loadLibraryRows(
        from start: Int,
        to end: Int,
        libraries: [BaseItemDto],
        userID: String,
        client: JellyfinClient,
        into rows: inout [HomeRow?]
    ) async -> Bool {
        await withTaskGroup(of: (Int, HomeRow?, Bool).self) { group in
            for index in start..<end {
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
            for await (index, row, ok) in group {
                rows[index] = row
                if !ok { reachable = false }
            }
            return reachable
        }
    }

    nonisolated private static func skeletonKind(for section: HomeScreenSection) -> HomeSlot.SkeletonKind {
        switch section {
        case .continueWatching:
            return .landscape
        case .mediaBar, .libraryRows:
            return .poster
        }
    }

    nonisolated private static func placeholderTitle(for section: HomeScreenSection) -> String? {
        switch section {
        case .continueWatching(let section):
            return section.title.orDefault(Strings.Home.continueWatching)
        case .mediaBar, .libraryRows:
            return nil
        }
    }

    // MARK: - Text formatting

    nonisolated private static func defaultDetailText(_ item: BaseItemDto) -> String {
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

    nonisolated static func detailLineText(for item: BaseItemDto, lines: [ContinueWatchingDetailLine]?) -> String {
        let lines = (lines?.isEmpty == false) ? lines! : [.timeRemaining]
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
                let formatter = DateFormatter()
                formatter.timeStyle = .short
                return Strings.Common.endsAt(formatter.string(from: endsAt))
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

    nonisolated private static func readableTime(ticks: Int) -> String {
        let totalMinutes = ticks / 10_000_000 / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    nonisolated private static func recencyDate(for item: BaseItemDto) -> Date {
        item.userData?.lastPlayedDate ?? item.dateCreated ?? .distantPast
    }
}

private extension Optional where Wrapped == Int {
    /// Falls back to `fallback` when the limit is missing or not positive, since configs may send `0`.
    nonisolated func orDefaultLimit(_ fallback: Int) -> Int {
        guard let self, self > 0 else { return fallback }
        return self
    }
}

private extension Optional where Wrapped == String {
    /// Falls back to `fallback` when the title is missing or empty, since configs may send `""`.
    nonisolated func orDefault(_ fallback: String) -> String {
        guard let self, !self.isEmpty else { return fallback }
        return self
    }
}

enum HomeRowKind {
    case poster(detailText: (BaseItemDto) -> String)
    case continueStyle(titleLine: ContinueWatchingTitleLine?, detailLines: [ContinueWatchingDetailLine]?)
}

struct HomeRow: Identifiable {
    let title: String
    let items: [BaseItemDto]
    let kind: HomeRowKind
    /// Set for library rows, so "See All" can load the full library.
    var libraryID: String?
    var collectionType: CollectionType?

    /// Stable across cache and network refreshes, so focus stays on the same row.
    var id: String {
        if let libraryID { return "library-\(libraryID)" }
        return "row-\(title)"
    }

    var isEmpty: Bool { items.isEmpty }
}

struct HomeSlot: Identifiable {
    enum SkeletonKind {
        case poster
        case landscape
    }

    let id = UUID()
    var rows: [HomeRow] = []
    var isLoading = true
    var skeletonKind: SkeletonKind = .poster
    var title: String?
}

