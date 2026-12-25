//
//  LibraryItemsModel.swift
//  Pelagica
//

import CoreGraphics
import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Nuke
import Observation

@MainActor
@Observable
final class LibraryItemsModel {
    nonisolated enum Query {
        case library(id: String?, collectionType: CollectionType?)
        /// All favorites of one type, for a "See All" page.
        case favorites(type: BaseItemKind)
    }

    nonisolated enum WatchFilter: String, CaseIterable {
        case all
        case unwatched
        case inProgress
        case watched

        nonisolated var itemFilter: ItemFilter? {
            switch self {
            case .all: nil
            case .unwatched: .isUnplayed
            case .inProgress: .isUnplayed
            case .watched: .isPlayed
            }
        }
    }

    let query: Query

    private(set) var items: IdentifiedArrayOf<BaseItemDto> = []
    private(set) var totalCount: Int?
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    /// Optional filter, so a caller can ask for exactly the same set as another request.
    var locationTypes: [LocationType]?
    var watchFilter: WatchFilter = .all

    private var loadedQueryKey: String?
    private var inProgressIDs: [String]?
    private var usesMirror = false
    private var localCursor: LibraryCursor?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var loadGeneration = 0

    var displayScale: CGFloat = 1
    let prefetchThreshold = 8
    private let batchSize = 48

    private var appState: AppState?
    private let artworkPrefetcher = ImagePrefetcher(destination: .diskCache)

    init(query: Query) {
        self.query = query
    }

    func bind(appState: AppState) {
        self.appState = appState
        artworkPrefetcher.isPaused = appState.remoteControl.isPlaying
    }

    /// A full page means there may be more. The server is not asked to count the library: that
    /// count runs over every matching item on each page, and no screen shows the number.
    private var lastPageWasFull = true

    var hasMore: Bool { lastPageWasFull }

    /// Changes whenever the filter does, so the view can reload with `.task(id:)`.
    var queryKey: String { watchFilter.rawValue }

    func reload(force: Bool = false) async {
        guard force || loadedQueryKey != queryKey else { return }
        cancelLoading()
        let generation = loadGeneration
        items = []
        inProgressIDs = nil
        errorMessage = nil
        totalCount = nil
        localCursor = nil
        usesMirror = false
        isLoadingMore = true
        // The mirror answers at once when this library is synced.
        if let mirror = appState?.mirror,
           let firstQuery = LibraryItemsPolicy.mirrorQuery(
               query: query,
               watchFilter: watchFilter,
               locationTypes: locationTypes,
               cursor: nil,
               limit: batchSize
           ) {
            let page = await mirror.libraryPage(firstQuery)
            guard generation == loadGeneration else { return }
            if let page {
                usesMirror = true
                await applyLocalPage(page, queryKey: queryKey, client: appState?.client)
                isLoadingMore = false
                return
            }
        }
        guard generation == loadGeneration else { return }
        if await seedHomeQuickIfNeeded(generation: generation) { return }
        guard generation == loadGeneration else { return }
        // The page from the last visit draws at once; the server answer replaces it below.
        if !force, let cached = await cachedPage() {
            guard generation == loadGeneration else { return }
            items = IdentifiedArray(validItems: cached.items)
            totalCount = cached.totalCount
        }
        guard generation == loadGeneration else { return }
        await loadMore(generation: generation)
    }

    nonisolated private struct CachedPage: Codable {
        let items: [BaseItemDto]
        let totalCount: Int?
    }

    private var shelfIdentity: (server: String, user: String)? {
        guard let url = appState?.activeProfile?.serverURL, let user = appState?.currentUser?.id else { return nil }
        return (url.absoluteString, user)
    }

    private var pageKey: String { "page-\(queryKey)-\(watchFilter.rawValue)" }

    private func cachedPage() async -> CachedPage? {
        guard let identity = shelfIdentity else { return nil }
        return await ShelfCache.loadJSONAsync(
            CachedPage.self,
            key: pageKey,
            server: identity.server,
            user: identity.user
        )
    }

    private func savePage() {
        guard let identity = shelfIdentity, !items.isEmpty else { return }
        ShelfCache.saveJSON(
            CachedPage(items: items.map { $0.withoutMediaSources() }, totalCount: totalCount),
            key: pageKey,
            server: identity.server,
            user: identity.user
        )
    }

    func loadMoreIfNeeded(at index: Int) {
        guard LibraryItemsPolicy.shouldLoadMore(
            at: index,
            itemCount: items.count,
            hasMore: hasMore,
            isLoadingMore: isLoadingMore,
            threshold: prefetchThreshold
        ) else { return }

        isLoadingMore = true
        let generation = loadGeneration
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            await self?.loadMore(generation: generation)
        }
    }

    private func loadMore(generation: Int, limit: Int? = nil) async {
        let requestedQueryKey = queryKey
        let requestLimit = limit ?? batchSize
        defer { if generation == loadGeneration { isLoadingMore = false } }
        guard generation == loadGeneration, let client = appState?.client,
              let userID = appState?.currentUser?.id else { return }
        if usesMirror {
            await loadMoreFromMirror(
                client: client,
                requestedQueryKey: requestedQueryKey,
                generation: generation
            )
            return
        }
        guard var parameters = LibraryItemsPolicy.requestParameters(
            for: .init(query: query, watchFilter: watchFilter, locationTypes: locationTypes),
            startIndex: items.count,
            userID: userID,
            limit: requestLimit
        ) else { return }
        do {
            guard try await applyWatchFilter(
                to: &parameters,
                client: client,
                requestedQueryKey: requestedQueryKey,
                generation: generation
            ) else { return }
            let result = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value
            guard generation == loadGeneration, requestedQueryKey == queryKey else { return }
            applyPage(
                result,
                startIndex: parameters.startIndex,
                queryKey: requestedQueryKey,
                client: client,
                pageLimit: requestLimit
            )
        } catch {
            guard generation == loadGeneration else { return }
            handleLoadError(error)
        }
    }

    private func loadMoreFromMirror(
        client: JellyfinClient,
        requestedQueryKey: String,
        generation: Int
    ) async {
        guard let mirror = appState?.mirror,
              let mirrorQuery = LibraryItemsPolicy.mirrorQuery(
                  query: query,
                  watchFilter: watchFilter,
                  locationTypes: locationTypes,
                  cursor: localCursor,
                  limit: batchSize
              ) else {
            lastPageWasFull = false
            return
        }
        let page = await mirror.libraryPage(mirrorQuery)
        guard generation == loadGeneration else { return }
        guard let page else {
            lastPageWasFull = false
            return
        }
        await applyLocalPage(page, queryKey: requestedQueryKey, client: client)
    }

    private func applyWatchFilter(
        to parameters: inout Paths.GetItemsParameters,
        client: JellyfinClient,
        requestedQueryKey: String,
        generation: Int
    ) async throws -> Bool {
        switch LibraryItemsPolicy.watchFilterMode(query: query, watchFilter: watchFilter) {
        case .unchanged:
            return true
        case .replaceFilters(let filters):
            parameters.filters = filters
            return true
        case .tvSeriesInProgress:
            let ids: [String]
            if let inProgressIDs {
                ids = inProgressIDs
            } else {
                ids = try await fetchInProgressSeriesIDs(client: client)
                guard generation == loadGeneration, requestedQueryKey == queryKey else { return false }
                inProgressIDs = ids
            }
            guard !ids.isEmpty else {
                loadedQueryKey = requestedQueryKey
                totalCount = 0
                lastPageWasFull = false
                return false
            }
            parameters.ids = ids
            return true
        }
    }

    private func applyPage(
        _ result: BaseItemDtoQueryResult,
        startIndex: Int?,
        queryKey requestedQueryKey: String,
        client: JellyfinClient,
        pageLimit: Int
    ) {
        let page = result.items ?? []
        items.append(validItems: page)
        let outcome = LibraryItemsPolicy.serverPageOutcome(
            items: items,
            pageCount: page.count,
            totalRecordCount: result.totalRecordCount,
            batchSize: pageLimit
        )
        lastPageWasFull = outcome.lastPageWasFull
        loadedQueryKey = requestedQueryKey
        totalCount = outcome.totalCount
        if startIndex == 0 {
            savePage()
            warmFirstScreen(client: client)
        }
    }

    /// The grid opens on the first cards, so their artwork is worth fetching at once. Card width
    /// matches the grid posters, so warmed images use the same cache keys. Prefetching writes to
    /// the disk cache only, so the posters are not decoded until they are visible.
}

@MainActor
extension LibraryItemsModel {

    /// Pauses prefetching while the player is open so playback gets the network and CPU.
    func setPlayerActive(_ isPlaying: Bool) {
        artworkPrefetcher.isPaused = isPlaying
    }

    private func handleLoadError(_ error: Error) {
        guard !Task.isCancelled else { return }
        if error is CancellationError { return }
        if let urlError = error as? URLError, urlError.code == .cancelled { return }
        errorMessage = Strings.Library.loadItemsError
    }

    /// Cancels the current load. Called when the query changes or the view goes away.
    func cancelLoading() {
        loadGeneration += 1
        loadTask?.cancel()
        loadTask = nil
        isLoadingMore = false
        artworkPrefetcher.stopPrefetching()
    }

    /// Reuses Home's 11 quick items until the full mirror walk has the library.
    private func seedHomeQuickIfNeeded(generation: Int) async -> Bool {
        guard generation == loadGeneration,
              watchFilter == .all,
              locationTypes == nil,
              case .library(let id, let collectionType) = query,
              let id,
              let collectionType,
              collectionType == .movies || collectionType == .tvshows,
              let database = appState?.mirror.database else { return false }
        guard let quick = await database.homeQuickItems(
            libraryID: id,
            collectionType: collectionType.rawValue
        ), quick.count == MirrorSyncEngine.homeQuickLimit,
              generation == loadGeneration else { return false }
        items = IdentifiedArray(validItems: quick)
        warmFirstScreen(client: appState?.client)
        await loadMore(generation: generation, limit: batchSize - quick.count)
        return true
    }

    private func applyLocalPage(
        _ page: MirrorLibraryPage,
        queryKey requestedQueryKey: String,
        client: JellyfinClient?
    ) async {
        guard requestedQueryKey == queryKey else { return }
        let wasEmpty = items.isEmpty
        items.append(validItems: page.items)
        let outcome = LibraryItemsPolicy.localPageOutcome(items: items, page: page)
        lastPageWasFull = outcome.lastPageWasFull
        loadedQueryKey = requestedQueryKey
        totalCount = outcome.totalCount
        localCursor = outcome.cursor
        if wasEmpty, !items.isEmpty {
            warmFirstScreen(client: client)
        }
    }

    private func warmFirstScreen(client: JellyfinClient?) {
        guard let client, appState?.remoteControl.isPlaying != true else { return }
        let width = PelagicaTheme.posterWidth
        let scale = displayScale
        let pixelWidth = Int((width * scale).rounded())
        let pixelHeight = Int((Double(pixelWidth) / (2.0 / 3.0)).rounded())
        let requests = items.prefix(18).compactMap { item in
            ArtworkURL.card(
                for: item,
                client: client,
                pixelWidth: pixelWidth,
                pixelHeight: pixelHeight
            ).flatMap { ArtworkImage.request(for: $0) }
        }
        guard !requests.isEmpty else { return }
        artworkPrefetcher.stopPrefetching()
        artworkPrefetcher.startPrefetching(with: requests)
    }

    /// Series with a resumable episode. Only the episode ids are needed, so the request
    /// skips images, user data and the total count.
    private func fetchInProgressSeriesIDs(client: JellyfinClient) async throws -> [String] {
        guard case .library(let id, _) = query, let userID = appState?.currentUser?.id else { return [] }
        var parameters = Paths.GetItemsParameters(userID: userID)
        parameters.isRecursive = true
        parameters.includeItemTypes = [.episode]
        parameters.filters = [.isResumable]
        parameters.enableUserData = false
        parameters.enableImages = false
        parameters.enableTotalRecordCount = false
        parameters.parentID = id
        let items = try await client.send(Paths.userItems(userID: userID, parameters: parameters)).value.items ?? []
        return Array(Set(items.compactMap(\.seriesID)))
    }
}
