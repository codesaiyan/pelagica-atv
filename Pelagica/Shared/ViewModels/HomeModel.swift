//
//  HomeModel.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

@MainActor
@Observable
final class HomeModel {
    var slots: [HomeSlot] = [] {
        didSet { rows = Self.flattenedRows(slots) }
    }
    /// The non-empty rows shown on Home, kept in sync when slot rows change.
    private(set) var rows: IdentifiedArrayOf<HomeRow> = []
    var isLoadingConfig = true
    var mediaBarItems: [BaseItemDto] = []
    var mediaBarShowFavoriteButton = false
    var hasMediaBarSection = false
    /// Set when a row request fails at the transport level, so the rest are not sent to a server
    /// that is not answering.
    var serverUnreachable = false

    var appState: AppState?
    /// The tab keeps this model alive, so a return to Home refreshes the progress rows only.
    var hasLoaded = false

    @ObservationIgnored private var mirrorRefreshTask: Task<Void, Never>?
    @ObservationIgnored private(set) var mirrorRefreshGeneration = 0
    @ObservationIgnored private var excludedContinueWatchingIDsCache: Set<String>?
    @ObservationIgnored private var shelfNeedsSave = false
    private let clock: any Clock<Duration>

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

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
        let sections = HomeSectionPolicy.contentSections

        slots = HomeSectionPolicy.loadingSlots(for: sections)
        excludedContinueWatchingIDsCache = nil
        isLoadingConfig = false
        appState?.mirror.refresh()
        await appState?.mirror.waitForDatabase()
        if await applyMirrorHome(sections) {
            await loadMediaBarIfNeeded(mediaBarSection, client: client)
            await loadLibraryRows(sections, client: client)
            saveShelf(sections)
            return
        }
        await applyCachedShelf(sections)
        await loadRemoteSections(sections, mediaBarSection: mediaBarSection, client: client)
        saveShelf(sections)
    }

    func configureMediaBar(from sections: [HomeScreenSection]) -> MediaBarSection? {
        let mediaBarSection = HomeSectionPolicy.mediaBarSection(in: sections)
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
                    mergeRows(into: index, rows: rows)
                case .mediaBar(let items):
                    mediaBarItems = items
                    // Empty result doesn't leave media bar loading forever
                    if items.isEmpty { hasMediaBarSection = false }
                }
            }
        }
    }

    // MARK: - Mirror

    /// Draws the local mirror when it has data. Returns false until the first sync produces rows.
    func applyMirrorHome(_ sections: [HomeScreenSection]) async -> Bool {
        guard let mirror = appState?.mirror, await mirror.isReady(),
              let snapshot = await mirror.homeSnapshot(
                  continueLimit: HomeSectionPolicy.continueLimit(in: HomeLayout.sections)
              ) else { return false }
        applyMirrorSnapshot(snapshot, sections: sections)
        return true
    }

    /// Coalesces mirror changes into one pending home refresh.
    func scheduleMirrorRefresh() {
        mirrorRefreshTask?.cancel()
        let clock = self.clock
        mirrorRefreshTask = Task { [weak self] in
            try? await clock.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await self?.mirrorDidUpdate()
        }
    }

    /// Called when a background mirror sync commits new rows.
    func mirrorDidUpdate() async {
        mirrorRefreshGeneration += 1
        let generation = mirrorRefreshGeneration
        guard let mirror = appState?.mirror, await mirror.isReady(),
              let snapshot = await mirror.homeSnapshot(
                  continueLimit: HomeSectionPolicy.continueLimit(in: HomeLayout.sections)
              ) else { return }
        // A newer refresh already started; this snapshot is stale.
        guard generation == mirrorRefreshGeneration else { return }
        applyContinueWatching(snapshot, sections: HomeSectionPolicy.contentSections)
    }

    func applyMirrorSnapshot(_ snapshot: MirrorHomeSnapshot, sections: [HomeScreenSection]) {
        let updates = HomeSnapshotRows.snapshot(
            snapshot,
            sections: sections,
            calendar: .current
        )
        for (index, rows) in updates where index < slots.count {
            mergeRows(into: index, rows: rows)
        }
    }

    func applyContinueWatching(_ snapshot: MirrorHomeSnapshot, sections: [HomeScreenSection]) {
        guard let index = sections.firstIndex(where: { if case .continueWatching = $0 { return true }; return false }),
              index < slots.count else { return }
        let section = sections[index]
        let row = HomeRow(
            title: HomeSectionPolicy.continueWatchingTitle(for: section),
            items: snapshot.continueWatching,
            kind: HomeSectionPolicy.rowKind(for: section, calendar: .current)
                ?? .poster(detailText: HomeRowText.defaultDetailText(calendar: .current))
        )
        mergeRows(into: index, rows: [row])
    }

    /// Replaces rows by stable row id, so a refresh keeps the same slot and row identity.
    func mergeRows(into index: Int, rows newRows: [HomeRow]) {
        guard index < slots.count else { return }
        var slot = slots[index]
        let merged = HomeRowMerge.mergeResult(existing: slot.rows, newRows: newRows)
        slot.rows = merged.rows
        slot.isLoading = false
        slots[index] = slot
        if merged.shelfChanged { shelfNeedsSave = true }
        excludedContinueWatchingIDsCache = nil
    }

    /// Flattens slot rows in one pass. Empty rows stay hidden from the screen.
    private static func flattenedRows(_ slots: [HomeSlot]) -> IdentifiedArrayOf<HomeRow> {
        var rows = IdentifiedArrayOf<HomeRow>()
        for slot in slots {
            for row in slot.rows where !row.isEmpty {
                rows.updateOrAppend(row)
            }
        }
        return rows
    }

    // MARK: - Hero slides

    /// Hero slides exclude titles already shown in Continue Watching. Built once per row result.
    func heroSlides() -> [BaseItemDto] {
        guard !mediaBarItems.isEmpty else { return [] }
        let excluded = excludedContinueWatchingIDs()
        return mediaBarItems.filter { item in
            guard let id = item.id else { return true }
            return !excluded.contains(id)
        }
    }

    private func excludedContinueWatchingIDs() -> Set<String> {
        if let cached = excludedContinueWatchingIDsCache { return cached }
        var ids: Set<String> = []
        for slot in slots {
            for row in slot.rows {
                guard case .continueStyle = row.kind else { continue }
                for item in row.items {
                    if let id = item.id { ids.insert(id) }
                    if let seriesID = item.seriesID, !seriesID.isEmpty { ids.insert(seriesID) }
                }
            }
        }
        excludedContinueWatchingIDsCache = ids
        return ids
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
        let cachedRows = await ShelfCache.loadAsync(server: identity.server, user: identity.user)
        let grouped = HomeSnapshotRows.cached(
            cachedRows,
            sections: sections,
            calendar: .current
        )
        for (index, rows) in grouped where index < slots.count && slots[index].rows.isEmpty {
            mergeRows(into: index, rows: rows)
        }
    }

    func saveShelf(_ sections: [HomeScreenSection]) {
        guard shelfNeedsSave, let identity = shelfIdentity else { return }
        var rows: [CachedHomeRow] = []
        for (index, slot) in slots.enumerated() where index < sections.count {
            for row in slot.rows {
                rows.append(CachedHomeRow(
                    index: index,
                    title: row.title,
                    items: row.items.map { $0.withoutMediaSources() },
                    libraryID: row.libraryID,
                    collectionType: row.collectionType
                ))
            }
        }
        ShelfCache.save(rows, server: identity.server, user: identity.user)
        shelfNeedsSave = false
    }

    func refreshProgressRows() async {
        guard let client = appState?.client, !isLoadingConfig else { return }
        // The player writes its own progress; refetching now only repeats that work.
        guard appState?.remoteControl.isPlaying != true else { return }
        await appState?.mirror.waitForDatabase()

        let sections = HomeSectionPolicy.contentSections
        guard sections.count == slots.count else { return }

        if appState?.remoteControl.isConnected == true {
            await appState?.mirror.refreshProgressIfNeeded()
        }

        if let mirror = appState?.mirror, await mirror.isReady(),
           let snapshot = await mirror.homeSnapshot(
               continueLimit: HomeSectionPolicy.continueLimit(in: HomeLayout.sections)
           ) {
            applyContinueWatching(snapshot, sections: sections)
            return
        }

        await withTaskGroup(of: (Int, [HomeRow]).self) { group in
            for (index, section) in sections.enumerated() where HomeSectionPolicy.showsProgress(section) {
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
