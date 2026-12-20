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
    @Published var slots: [HomeSlot] = []
    @Published var isLoadingConfig = true
    @Published var mediaBarItems: [BaseItemDto] = []
    @Published var mediaBarShowFavoriteButton = false
    @Published var hasMediaBarSection = false
    /// Set when a row request fails at the transport level, so the rest are not sent to a server
    /// that is not answering.
    @Published var serverUnreachable = false

    var appState: AppState?
    /// The tab keeps this model alive, so a return to Home refreshes the progress rows only.
    var hasLoaded = false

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
        let mediaBarSection = configureMediaBar(from: allSections)
        let sections = Self.contentSections

        slots = sections.map {
            HomeSlot(skeletonKind: Self.skeletonKind(for: $0), title: Self.placeholderTitle(for: $0))
        }
        isLoadingConfig = false
        appState?.mirror.refresh()
        await appState?.mirror.waitForDatabase()
        if await applyMirrorHome(sections) {
            await loadMediaBarIfNeeded(mediaBarSection, client: client)
            return
        }
        await applyCachedShelf(sections)
        await loadRemoteSections(sections, mediaBarSection: mediaBarSection, client: client)
        saveShelf(sections)
    }

    func configureMediaBar(from sections: [HomeScreenSection]) -> MediaBarSection? {
        let mediaBarSection = sections.compactMap { section -> MediaBarSection? in
            guard case .mediaBar(let mediaBar) = section else { return nil }
            return mediaBar
        }.first
        hasMediaBarSection = mediaBarSection != nil
        mediaBarShowFavoriteButton = mediaBarSection?.showFavoriteButton ?? false
        return mediaBarSection
    }

    func loadMediaBarIfNeeded(_ section: MediaBarSection?, client: JellyfinClient) async {
        guard section != nil else { return }
        let items = await fetchMediaBarItems(client: client)
        mediaBarItems = items
        if items.isEmpty { hasMediaBarSection = false }
    }

    func loadRemoteSections(
        _ sections: [HomeScreenSection],
        mediaBarSection: MediaBarSection?,
        client: JellyfinClient
    ) async {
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
    }

    // MARK: - Mirror

    static var contentSections: [HomeScreenSection] {
        HomeLayout.sections.filter { section in
            if case .mediaBar = section { return false }
            return true
        }
    }

    static var continueLimit: Int {
        for section in HomeLayout.sections {
            if case .continueWatching(let config) = section {
                return config.limit.orDefaultLimit(20)
            }
        }
        return 20
    }

    /// Draws the local mirror when it has data. Returns false until the first sync produces rows.
    func applyMirrorHome(_ sections: [HomeScreenSection]) async -> Bool {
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

    func applyMirrorSnapshot(_ snapshot: MirrorHomeSnapshot, sections: [HomeScreenSection]) {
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

    func applyContinueWatching(_ snapshot: MirrorHomeSnapshot, sections: [HomeScreenSection]) {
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
    func mergeRows(into index: Int, rows newRows: [HomeRow]) {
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

    var shelfIdentity: (server: String, user: String)? {
        guard let url = appState?.activeProfile?.serverURL, let user = appState?.currentUser?.id else { return nil }
        return (url.absoluteString, user)
    }

    /// Draws the rows of the last visit until the server answers. A slot the network has already
    /// filled is left alone.
    func applyCachedShelf(_ sections: [HomeScreenSection]) async {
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

    func saveShelf(_ sections: [HomeScreenSection]) {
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

    nonisolated static func showsProgress(_ section: HomeScreenSection) -> Bool {
        switch section {
        case .continueWatching:
            return true
        default:
            return false
        }
    }

}

extension Optional where Wrapped == Int {
    /// Falls back to `fallback` when the limit is missing or not positive, since configs may send `0`.
    nonisolated func orDefaultLimit(_ fallback: Int) -> Int {
        guard let self, self > 0 else { return fallback }
        return self
    }
}

extension Optional where Wrapped == String {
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
