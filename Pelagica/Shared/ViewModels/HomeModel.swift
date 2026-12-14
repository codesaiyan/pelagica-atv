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

        enum LoadResult {
            case rows(index: Int, [HomeRow])
            case mediaBar([BaseItemDto])
        }

        await withTaskGroup(of: LoadResult.self) { group in
            if let mediaBarSection {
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
    }

    func refreshProgressRows() async {
        guard let client = appState?.client, !isLoadingConfig else { return }
        // The player writes its own progress; refetching now only repeats that work.
        guard appState?.remoteControl.isPlaying != true else { return }

        let sections = HomeLayout.sections.filter { section in
            if case .mediaBar = section { return false }
            return true
        }
        guard sections.count == slots.count else { return }

        await withTaskGroup(of: (Int, [HomeRow]).self) { group in
            for (index, section) in sections.enumerated() where Self.showsProgress(section) {
                group.addTask {
                    (index, await self.fetchRows(for: section, client: client))
                }
            }

            for await (index, rows) in group where index < slots.count {
                let oldRows = slots[index].rows
                slots[index].rows = rows.enumerated().map { offset, row in
                    var row = row
                    if offset < oldRows.count { row.id = oldRows[offset].id }
                    return row
                }
                slots[index].isLoading = false
            }
        }
    }

    nonisolated private static func showsProgress(_ section: HomeScreenSection) -> Bool {
        switch section {
        case .continueWatching, .nextUp, .resume:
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
                kind: .continueStyle(titleLine: section.titleLine, detailLines: section.detailLine, useSeriesImage: section.useSeriesImage ?? false)
            )]

        case .nextUp(let section):
            let items = await fetchNextUp(client: client, limit: section.limit.orDefaultLimit(20))
            return [HomeRow(
                title: section.title.orDefault(Strings.Home.nextUp),
                items: items,
                kind: .continueStyle(titleLine: section.titleLine, detailLines: section.detailLine, useSeriesImage: section.useSeriesImage ?? false)
            )]
            
        case .resume(let section):
            let items = await fetchResume(client: client, limit: section.limit.orDefaultLimit(20))
            return [HomeRow(
                title: section.title.orDefault(Strings.Common.resume),
                items: items,
                kind: .continueStyle(titleLine: section.titleLine, detailLines: section.detailLine, useSeriesImage: section.useSeriesImage ?? false)
            )]

        case .libraryRows:
            return await fetchLibraryRows(client: client)

        case .mediaBar:
            return []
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
                enableUserData: true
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
                let result = try await client.send(Paths.getResumeItems(parameters: .init(
                    userID: userID,
                    limit: limit,
                    enableUserData: true,
                    includeItemTypes: [.movie, .episode]
                ))).value
                return result.items ?? []
            } catch {
                return []
            }
        }()
        async let nextUp: [BaseItemDto] = fetchNextUpItems(client: client, userID: userID, limit: limit, enableResumable: nil)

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

    private func fetchNextUp(client: JellyfinClient, limit: Int) async -> [BaseItemDto] {
        guard let userID = appState?.currentUser?.id else { return [] }
        return await fetchNextUpItems(client: client, userID: userID, limit: limit, enableResumable: false)
    }

    private func fetchNextUpItems(client: JellyfinClient, userID: String, limit: Int, enableResumable: Bool?) async -> [BaseItemDto] {
        do {
            let result = try await client.send(Paths.getNextUp(parameters: .init(
                userID: userID,
                limit: limit,
                enableUserData: true,
                enableResumable: enableResumable
            ))).value
            return result.items ?? []
        } catch {
            return []
        }
    }
    
    private func fetchResume(client: JellyfinClient, limit: Int) async -> [BaseItemDto] {
        guard let userID = appState?.currentUser?.id else { return [] }
        return await fetchResumeItems(client: client, userID: userID, limit: limit)
    }
    
    private func fetchResumeItems(client: JellyfinClient, userID: String, limit: Int) async -> [BaseItemDto] {
        do {
            let result = try await client.send(Paths.getResumeItems(parameters: .init(
                userID: userID,
                limit: limit,
                enableUserData: true,
            ))).value
            return result.items ?? []
        } catch {
            return []
        }
    }

    /// Same count as the row shows. See All asks the server on its own.
    private static let rowLimit = 10
    private static let mediaBarLimit = 10

    private static let libraryItemTypes: [CollectionType: [BaseItemKind]] = [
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
        let known = appState?.currentUser?.configuration
        if known == nil {
            let user = try? await client.send(Paths.getCurrentUser).value
            return Set((user?.configuration?.myMediaExcludes ?? []) + (user?.configuration?.latestItemsExcludes ?? []))
        }
        return Set((known?.myMediaExcludes ?? []) + (known?.latestItemsExcludes ?? []))
    }

    /// One row per library, showing its items.
    private func fetchLibraryRows(client: JellyfinClient) async -> [HomeRow] {
        guard let userID = appState?.currentUser?.id else { return [] }
        let views = await homeVisibleViews(client: client)

        let libraries = views.filter { view in
            guard let collectionType = view.collectionType, let id = view.id, let name = view.name else { return false }
            return Self.libraryItemTypes[collectionType] != nil && !id.isEmpty && !name.isEmpty
        }

        return await withTaskGroup(of: (Int, HomeRow?).self) { group in
            for (index, library) in libraries.enumerated() {
                group.addTask {
                    guard
                        let libraryID = library.id,
                        let name = library.name,
                        let collectionType = library.collectionType,
                        let types = Self.libraryItemTypes[collectionType]
                    else { return (index, nil) }

                    do {
                        // The server keeps a "latest" list per library, so this reads it
                        // instead of scanning the whole library for every row.
                        let items = try await client.send(Paths.getLatestMedia(parameters: .init(
                            userID: userID,
                            parentID: libraryID,
                            includeItemTypes: types,
                            enableImages: true,
                            imageTypeLimit: 1,
                            enableImageTypes: [.primary],
                            enableUserData: false,
                            // One extra tells us if the library holds more than the row shows.
                            limit: Self.rowLimit + 1,
                            isGroupItems: false
                        ))).value
                        guard !items.isEmpty else { return (index, nil) }
                        return (index, HomeRow(
                            title: name,
                            items: items,
                            kind: .poster(detailText: Self.defaultDetailText, useThumb: false),
                            libraryID: libraryID,
                            collectionType: collectionType
                        ))
                    } catch {
                        return (index, nil)
                    }
                }
            }

            var rows = [HomeRow?](repeating: nil, count: libraries.count)
            for await (index, row) in group {
                rows[index] = row
            }
            return rows.compactMap { $0 }
        }
    }

    nonisolated private static func skeletonKind(for section: HomeScreenSection) -> HomeSlot.SkeletonKind {
        switch section {
        case .continueWatching, .nextUp, .resume:
            return .landscape
        case .mediaBar, .libraryRows:
            return .poster
        }
    }

    nonisolated private static func placeholderTitle(for section: HomeScreenSection) -> String? {
        switch section {
        case .continueWatching(let section):
            return section.title.orDefault(Strings.Home.continueWatching)
        case .nextUp(let section):
            return section.title.orDefault(Strings.Home.nextUp)
        case .resume(let section):
            return section.title.orDefault(Strings.Common.resume)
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
    case poster(detailText: (BaseItemDto) -> String, useThumb: Bool)
    case continueStyle(titleLine: ContinueWatchingTitleLine?, detailLines: [ContinueWatchingDetailLine]?, useSeriesImage: Bool)
}

struct HomeRow: Identifiable {
    var id = UUID()
    let title: String
    let items: [BaseItemDto]
    let kind: HomeRowKind
    /// Set for library rows, so "See All" can load the full library.
    var libraryID: String?
    var collectionType: CollectionType?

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

