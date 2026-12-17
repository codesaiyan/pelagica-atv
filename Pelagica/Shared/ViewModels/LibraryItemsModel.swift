//
//  LibraryItemsModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import JellyfinAPI
import Nuke
import UIKit

@MainActor
final class LibraryItemsModel: ObservableObject {
    enum Query {
        case library(id: String?, collectionType: CollectionType?)
        /// All favorites of one type, for a "See All" page.
        case favorites(type: BaseItemKind)
    }

    enum WatchFilter: String, CaseIterable {
        case all
        case unwatched
        case inProgress
        case watched

        var itemFilter: ItemFilter? {
            switch self {
            case .all: nil
            case .unwatched: .isUnplayed
            case .inProgress: .isUnplayed
            case .watched: .isPlayed
            }
        }
    }

    let query: Query

    @Published private(set) var items: [BaseItemDto] = []
    @Published private(set) var totalCount: Int?
    @Published private(set) var isLoadingMore = false
    @Published private(set) var errorMessage: String?
    /// Optional filter, so a caller can ask for exactly the same set as another request.
    var locationTypes: [LocationType]?
    @Published var watchFilter: WatchFilter = .all

    private var loadedQueryKey: String?
    private var inProgressIDs: [String]?

    let prefetchThreshold = 8
    private let batchSize = 48

    private var appState: AppState?
    private let artworkPrefetcher = ImagePrefetcher(destination: .diskCache)

    init(query: Query) {
        self.query = query
    }

    func bind(appState: AppState) {
        self.appState = appState
    }

    /// A full page means there may be more. The server is not asked to count the library: that
    /// count runs over every matching item on each page, and no screen shows the number.
    private var lastPageWasFull = true

    var hasMore: Bool { lastPageWasFull }

    /// Changes whenever the filter does, so the view can reload with `.task(id:)`.
    var queryKey: String { watchFilter.rawValue }

    func reload(force: Bool = false) async {
        guard force || loadedQueryKey != queryKey else { return }
        items = []
        inProgressIDs = nil
        errorMessage = nil
        totalCount = nil
        // The page from the last visit draws at once; the server answer replaces it below.
        if !force, let cached = await cachedPage() {
            items = cached.items
            totalCount = cached.totalCount
        }
        isLoadingMore = true
        await loadMore()
    }

    nonisolated private struct CachedPage: Codable, Sendable {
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
        return await ShelfCache.loadJSONAsync(CachedPage.self, key: pageKey, server: identity.server, user: identity.user)
    }

    private func savePage() {
        guard let identity = shelfIdentity, !items.isEmpty else { return }
        ShelfCache.saveJSON(CachedPage(items: items, totalCount: totalCount), key: pageKey, server: identity.server, user: identity.user)
    }

    func loadMoreIfNeeded(current item: BaseItemDto) {
        guard hasMore, !isLoadingMore else { return }
        guard let itemIndex = items.firstIndex(where: { $0.id == item.id }) else { return }
        guard itemIndex >= items.count - prefetchThreshold else { return }

        isLoadingMore = true
        Task { await loadMore() }
    }

    private func loadMore() async {
        let requestedQueryKey = queryKey
        defer { isLoadingMore = false }
        guard let client = appState?.client else { return }
        var parameters = Paths.GetItemsParameters(
            userID: appState?.currentUser?.id,
            locationTypes: locationTypes,
            startIndex: items.count,
            limit: batchSize
        )
        parameters.enableTotalRecordCount = false
        // The cards show the poster only.
        parameters.imageTypeLimit = 1
        parameters.enableImageTypes = [.primary]
        if let itemFilter = watchFilter.itemFilter {
            parameters.filters = [itemFilter]
        }
        switch query {
        case .library(let id, let collectionType):
            guard let id else { return }
            parameters.parentID = id
            switch collectionType {
            case .movies:
                parameters.isRecursive = true
                parameters.includeItemTypes = [.movie]
            case .tvshows:
                parameters.isRecursive = true
                parameters.includeItemTypes = [.series]
            default:
                parameters.isRecursive = false
            }
        case .favorites(let type):
            parameters.isRecursive = true
            parameters.includeItemTypes = [type]
            parameters.filters = (parameters.filters ?? []) + [.isFavorite]
        }
        do {
            if watchFilter == .inProgress {
                switch query {
                case .library(_, let collectionType) where collectionType == .movies:
                    parameters.filters = [.isResumable]
                case .library(_, let collectionType) where collectionType == .tvshows:
                    let ids: [String]
                    if let inProgressIDs {
                        ids = inProgressIDs
                    } else {
                        ids = try await fetchInProgressSeriesIDs(client: client)
                        guard requestedQueryKey == queryKey else { return }
                        inProgressIDs = ids
                    }
                    guard !ids.isEmpty else {
                        loadedQueryKey = requestedQueryKey
                        totalCount = 0
                        lastPageWasFull = false
                        return
                    }
                    parameters.ids = ids
                default:
                    parameters.filters = [.isResumable]
                }
            }
            let result = try await client.send(Paths.getItems(parameters: parameters)).value
            guard requestedQueryKey == queryKey else { return }
            let page = result.items ?? []
            items.append(contentsOf: page)
            lastPageWasFull = page.count >= batchSize
            loadedQueryKey = requestedQueryKey
            totalCount = result.totalRecordCount ?? items.count
            if parameters.startIndex == 0 {
                savePage()
                warmFirstScreen(client: client)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if error is CancellationError { return }
            if let urlError = error as? URLError, urlError.code == .cancelled { return }
            errorMessage = Strings.Library.loadItemsError
        }
    }

    /// The grid opens on the first cards, so their artwork is worth fetching at once. Card width
    /// matches the grid posters, so warmed images use the same cache keys. Prefetching writes to
    /// the disk cache only, so the posters are not decoded until they are visible.
    private func warmFirstScreen(client: JellyfinClient) {
        guard appState?.remoteControl.isPlaying != true else { return }
        let width = PelagicaTheme.posterWidth
        let scale = UIScreen.main.scale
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
        guard case .library(let id, _) = query else { return [] }
        var parameters = Paths.GetItemsParameters(userID: appState?.currentUser?.id)
        parameters.isRecursive = true
        parameters.includeItemTypes = [.episode]
        parameters.filters = [.isResumable]
        parameters.enableUserData = false
        parameters.enableImages = false
        parameters.enableTotalRecordCount = false
        parameters.parentID = id
        let items = try await client.send(Paths.getItems(parameters: parameters)).value.items ?? []
        return Array(Set(items.compactMap(\.seriesID)))
    }
}
