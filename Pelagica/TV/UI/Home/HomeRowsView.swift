//
//  HomeRowsView.swift
//  Pelagica
//
//  SwiftUI home rows with native scrolling and row snapping.
//  Card sizes, focus ring and row data stay Pelagica's.
//

import IdentifiedCollections
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct HomeRowsView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(HomeFocusModel.self) private var focusModel
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focusPrefetcher = ImagePrefetcher(destination: .memoryCache, maxConcurrentRequestCount: 8)
    @State private var focusPrefetchedRequests: [String: ImageRequest] = [:]
    @FocusState private var focusedCard: HomeCardFocus?
    @FocusState private var guardFocusedRow: String?
    @State private var lastFocusedCard: HomeCardFocus?
    @State private var releasedGuardRowID: String?
    @State private var cardCenters = HomeCardCenters()
    @State private var rowScrollPosition = ScrollPosition(edge: .top)
    @State private var screenOrigin: CGFloat = 0

    let rows: IdentifiedArrayOf<HomeRow>
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    let rowSnapping: RowSnapping
    var focusFirstCardRequest = 0

    private let rowDisplayLimit = 10

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutSpacing.large) {
                ForEach(rows) { row in
                    rowView(row)
                        .snappingRow(row.id, in: rowSnapping)
                }
            }
            .rowSnappingContent()

            // Room below the last row, so it can scroll up to the top too.
            Color.clear
                .containerRelativeFrame(.vertical)
        }
        .scrollIndicators(.hidden)
        .scrollPosition($rowScrollPosition)
        .snapsToRows(rowSnapping)
        .onChange(of: focusedCard) { _, newCard in
            handleFocusedCardChange(to: newCard)
        }
        .onChange(of: guardFocusedRow) { _, rowID in
            guard let rowID else { return }
            let target = HomeCardFocus(rowID: rowID, index: 0)
            lastFocusedCard = target
            focusedCard = target
        }
        .onChange(of: focusFirstCardRequest) { _, _ in
            Task { await focusFirstRowCard() }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: {
            screenOrigin = $0
        }
        .task(id: rows.map(\.id)) {
            focusPrefetcher.isPaused = appState.remoteControl.isPlaying
            prefetchFirstRowArtwork()
        }
        .task(id: focusedCard) {
            await updateGuardRelease()
        }
        .onChange(of: appState.remoteControl.isPlaying) { _, isPlaying in
            focusPrefetcher.isPaused = isPlaying
        }
        .onDisappear {
            focusPrefetcher.stopPrefetching()
        }
    }

    @ViewBuilder
    private func rowView(_ row: HomeRow) -> some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.snug) {
            if !row.title.isEmpty {
                Text(row.title)
                    .font(.rowHeading)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.leading, leadingInset)
                    .padding(.trailing, trailingInset)
            }

            switch row.kind {
            case .poster:
                posterRow(row)
            case .continueStyle:
                continueRow(row)
            }
        }
    }

    private func posterRow(_ row: HomeRow) -> some View {
        let route = seeAllRoute(for: row)
        let shownCount = min(row.items.count, rowDisplayLimit)
        return rail(guardRowID: HomeRowLayoutPolicy.usesLeadingFocusGuard(for: row.kind) ? row.id : nil) {
            ForEach(row.items.prefix(rowDisplayLimit).enumerated(), id: \.element.id) { index, item in
                let focusID = HomeCardFocus(rowID: row.id, index: index)
                PosterCard(
                    item: item,
                    client: appState.client,
                    displayScale: displayScale,
                    onFocus: { handleFocus($0) },
                    onSelect: { navigationCoordinator.openItem($0) },
                    homeFocus: $focusedCard,
                    homeFocusID: focusID,
                    focusInset: LayoutSpacing.snug,
                    focusEndInset: HomeRowLayoutPolicy.posterEndInset(
                        index: index,
                        shownCount: shownCount,
                        hasSeeAll: route != nil,
                        edgeInset: rowEdgeInset
                    )
                )
                .modifier(HomeCardCenterRecorder(id: focusID, centers: cardCenters))
            }
            if let route {
                let focusID = HomeCardFocus(rowID: row.id, index: shownCount)
                SeeAllCard(
                    action: { navigationCoordinator.homePath.append(route) },
                    homeFocus: $focusedCard,
                    homeFocusID: focusID,
                    focusInset: LayoutSpacing.snug,
                    focusEndInset: rowEdgeInset
                )
                .modifier(HomeCardCenterRecorder(id: focusID, centers: cardCenters))
            }
        }
    }

    private func continueRow(_ row: HomeRow) -> some View {
        rail(guardRowID: HomeRowLayoutPolicy.usesLeadingFocusGuard(for: row.kind) ? row.id : nil) {
            ForEach(row.items.enumerated(), id: \.element.id) { index, item in
                let focusID = HomeCardFocus(rowID: row.id, index: index)
                HomeLandscapeCard(
                    item: item,
                    client: appState.client,
                    displayScale: displayScale,
                    onFocus: { handleFocus($0) },
                    onSelect: { navigationCoordinator.openItem($0) },
                    homeFocus: $focusedCard,
                    homeFocusID: focusID,
                    focusInset: LayoutSpacing.snug,
                    focusEndInset: HomeRowLayoutPolicy.continueEndInset(
                        index: index,
                        itemCount: row.items.count,
                        edgeInset: rowEdgeInset
                    )
                )
                .modifier(HomeCardCenterRecorder(id: focusID, centers: cardCenters))
            }
        }
    }

    private func handleFocusedCardChange(to newCard: HomeCardFocus?) {
        guard let newCard else {
            if guardFocusedRow == nil {
                lastFocusedCard = nil
            }
            return
        }
        prefetchHeroNeighborhood(around: newCard)
        guard let previous = lastFocusedCard else {
            lastFocusedCard = newCard
            scrollToRow(newCard.rowID)
            return
        }
        guard previous.rowID != newCard.rowID else {
            lastFocusedCard = newCard
            return
        }
        let count = focusableCount(for: newCard.rowID)
        guard count > 0 else {
            lastFocusedCard = nil
            return
        }
        let target = nearestCard(
            in: newCard.rowID,
            count: count,
            to: cardCenters.center(for: previous),
            fallbackIndex: previous.index
        )
        lastFocusedCard = target
        if target != newCard {
            focusedCard = target
            prefetchHeroNeighborhood(around: target)
        }
        scrollToRow(target.rowID)
    }

    /// Focus scrolling lands the focused row at the top, matching the row snapping.
    private func scrollToRow(_ rowID: String) {
        guard let top = rowSnapping.rowTops[AnyHashable(rowID)] else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
            rowScrollPosition.scrollTo(y: top)
        }
    }

    private func nearestCard(in rowID: String, count: Int, to center: CGFloat?, fallbackIndex: Int) -> HomeCardFocus {
        let fallback = HomeCardFocus(rowID: rowID, index: min(fallbackIndex, count - 1))
        guard let center else { return fallback }
        let candidates = (0..<count).compactMap { index -> (HomeCardFocus, CGFloat)? in
            let id = HomeCardFocus(rowID: rowID, index: index)
            guard let candidateCenter = cardCenters.center(for: id) else { return nil }
            return (id, candidateCenter)
        }
        return candidates.min { abs($0.1 - center) < abs($1.1 - center) }?.0 ?? fallback
    }

    private func focusableCount(for rowID: String) -> Int {
        guard let row = rows[id: rowID] else { return 0 }
        switch row.kind {
        case .poster:
            let shownCount = min(row.items.count, rowDisplayLimit)
            return shownCount + (seeAllRoute(for: row) == nil ? 0 : 1)
        case .continueStyle:
            return row.items.count
        }
    }

    private func handleFocus(_ item: BaseItemDto) {
        focusModel.focus(item)
    }

    /// The last card needs this extra trailing room in its focus frame so its
    /// right edge keeps the same screen margin as the first card on the left.
    private var rowEdgeInset: CGFloat {
        HomeRowLayoutPolicy.rowEdgeInset(screenOrigin: screenOrigin, leadingInset: leadingInset)
    }

    private func rail<Content: View>(guardRowID: String?, @ViewBuilder content: () -> Content) -> some View {
        let activeGuardRowID = releasedGuardRowID == guardRowID ? nil : guardRowID
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: railSpacing) {
                // The guard scrolls with the row, so it only catches a left swipe from
                // the first card and never steals focus while the row is scrolled.
                if let activeGuardRowID {
                    focusGuardButton(rowID: activeGuardRowID)
                }
                content()
            }
            .padding(.leading, railLeadingInset(guardRowID: activeGuardRowID))
            .padding(.trailing, trailingInset)
            .padding(.vertical, LayoutSpacing.medium)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }

    private var railSpacing: CGFloat { PelagicaTheme.cardSpacing - 2 * LayoutSpacing.snug }

    private func seeAllRoute(for row: HomeRow) -> HomeSeeAllRoute? {
        guard case .poster = row.kind,
              row.items.count > rowDisplayLimit,
              let libraryID = row.libraryID,
              let collectionType = row.collectionType
        else { return nil }
        return HomeSeeAllRoute(
            title: row.title,
            libraryID: libraryID,
            collectionType: collectionType.rawValue
        )
    }
}

// MARK: - Row focus helpers

extension HomeRowsView {
    private func focusFirstRowCard() async {
        await Task.yield()
        guard let firstRow = rows.first, !firstRow.items.isEmpty else { return }
        let target = HomeCardFocus(rowID: firstRow.id, index: 0)
        lastFocusedCard = target
        focusedCard = target
        scrollToRow(firstRow.id)
    }

    private func updateGuardRelease() async {
        let rowID = focusedCard?.rowID
        guard let focusedCard, focusedCard.index == 0, let rowID,
              let row = rows[id: rowID],
              HomeRowLayoutPolicy.releasesLeadingGuardAfterSettle(for: row.kind) else {
            releasedGuardRowID = nil
            return
        }
        try? await Task.sleep(for: HomeRowLayoutPolicy.continueGuardReleaseDelay)
        guard !Task.isCancelled, self.focusedCard == focusedCard else { return }
        releasedGuardRowID = rowID
    }

    private func focusGuardButton(rowID: String) -> some View {
        Button {} label: {
            Color.clear
                .frame(
                    width: LayoutSpacing.hairline,
                    height: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
                )
        }
        .buttonStyle(PlainActionButtonStyle())
        .focused($guardFocusedRow, equals: rowID)
        .focusEffectDisabled()
        .accessibilityHidden(true)
    }

    private func railLeadingInset(guardRowID: String?) -> CGFloat {
        guard guardRowID != nil else { return leadingInset }
        return HomeRowLayoutPolicy.guardLeadingInset(
            leadingInset: leadingInset,
            spacing: railSpacing,
            guardWidth: LayoutSpacing.hairline
        )
    }
}

// MARK: - Hero artwork prefetch

extension HomeRowsView {
    private func prefetchFirstRowArtwork() {
        guard let row = rows.first else { return }
        prefetchHeroArtwork(for: Array(rowItems(row).prefix(3)))
    }

    /// Prefetches the focused card, its nearest horizontal neighbors, and the
    /// nearest card in the rows above and below so hero artwork is ready.
    private func prefetchHeroNeighborhood(around card: HomeCardFocus) {
        guard let row = rows[id: card.rowID] else { return }
        let items = rowItems(row)
        guard !items.isEmpty else { return }
        let center = min(max(card.index, 0), items.count - 1)
        var indices = [center]
        for offset in 1...2 {
            if center + offset < items.count { indices.append(center + offset) }
            if center - offset >= 0 { indices.append(center - offset) }
        }
        var prefetchedItems = indices.map { items[$0] }
        if let rowIndex = rows.index(id: card.rowID) {
            for neighborIndex in [rowIndex - 1, rowIndex + 1] where rows.indices.contains(neighborIndex) {
                let neighborRow = rows[neighborIndex]
                let neighborItems = rowItems(neighborRow)
                guard !neighborItems.isEmpty else { continue }
                let target = nearestCard(
                    in: neighborRow.id,
                    count: neighborItems.count,
                    to: cardCenters.center(for: card),
                    fallbackIndex: card.index
                )
                if neighborItems.indices.contains(target.index) {
                    prefetchedItems.append(neighborItems[target.index])
                }
            }
        }
        prefetchHeroArtwork(for: prefetchedItems)
    }

    private func rowItems(_ row: HomeRow) -> [BaseItemDto] {
        switch row.kind {
        case .poster:
            Array(row.items.prefix(rowDisplayLimit))
        case .continueStyle:
            Array(row.items)
        }
    }

    private func prefetchHeroArtwork(for items: [BaseItemDto]) {
        let requests = HomeHeroArtwork.prefetchRequests(for: items, client: appState.client)
        var next: [String: ImageRequest] = [:]
        var added: [ImageRequest] = []
        for request in requests {
            guard let key = request.url?.absoluteString, next[key] == nil else { continue }
            next[key] = request
            if focusPrefetchedRequests[key] == nil {
                added.append(request)
            }
        }
        let stale = focusPrefetchedRequests.filter { next[$0.key] == nil }.map(\.value)
        if !stale.isEmpty {
            focusPrefetcher.stopPrefetching(with: stale)
        }
        focusPrefetchedRequests = next
        guard !added.isEmpty else { return }
        focusPrefetcher.priority = .high
        focusPrefetcher.startPrefetching(with: added)
    }
}
