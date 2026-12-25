//
//  HomeRowsView.swift
//  Pelagica
//
//  SwiftUI home rows with native scrolling and row snapping.
//  Card sizes, focus ring and row data stay Pelagica's.
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct HomeRowsView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(HomeFocusModel.self) private var focusModel
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedCard: HomeCardFocus?
    @FocusState private var guardFocusedRow: String?
    @State private var lastFocusedCard: HomeCardFocus?
    @State private var releasedGuardRowID: String?
    @State private var cardCenters = HomeCardCenters()
    @State private var rowScrollPosition = ScrollPosition(edge: .top)
    @State private var screenOrigin: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0

    let rows: IdentifiedArrayOf<HomeRow>
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    let rowSnapping: RowSnapping
    var activeRowTitleOffset: Binding<CGFloat?>?
    var focusFirstCardRequest = 0

    private let rowDisplayLimit = 10

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: LayoutSpacing.none) {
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
        .onAppear { rowSnapping.rowCount = rows.count }
        .onChange(of: rows.count) { _, count in rowSnapping.rowCount = count }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        .onChange(of: focusedCard) { _, newCard in handleFocusedCardChange(to: newCard) }
        .onChange(of: guardFocusedRow) { _, rowID in
            guard let rowID else { return }
            let target = HomeCardFocus(rowID: rowID, index: 0)
            lastFocusedCard = target
            focusedCard = target
        }
        .onChange(of: focusFirstCardRequest) { _, _ in Task { await focusFirstRowCard() } }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { screenOrigin = $0 }
        .task(id: focusedCard) { await updateGuardRelease() }
        .task(id: focusedCard) { await warmFocusedCard() }
    }

    private func handleFocusedCardChange(to newCard: HomeCardFocus?) {
        guard let newCard else {
            if guardFocusedRow == nil {
                lastFocusedCard = nil
            }
            return
        }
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
        }
        scrollToRow(target.rowID)
    }

    /// Focus scrolling lands the focused row at the top, matching the row snapping.
    private func scrollToRow(_ rowID: String) {
        let top: CGFloat?
        if viewportHeight > 0, let index = rows.index(id: rowID) {
            top = CGFloat(index) * viewportHeight
        } else {
            top = rowSnapping.rowTops[AnyHashable(rowID)]
        }
        guard let top else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
            rowScrollPosition.scrollTo(y: top)
        }
    }

    private func nearestCard(in rowID: String, count: Int, to center: CGFloat?, fallbackIndex: Int) -> HomeCardFocus {
        let fallback = HomeCardFocus(rowID: rowID, index: min(fallbackIndex, count - 1))
        guard let center else { return fallback }
        var best = fallback
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for index in 0..<count {
            let id = HomeCardFocus(rowID: rowID, index: index)
            guard let candidateCenter = cardCenters.center(for: id) else { continue }
            let distance = abs(candidateCenter - center)
            if distance < bestDistance {
                best = id
                bestDistance = distance
            }
        }
        return best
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

    /// Warms the focused card's hero pair. The task cancels when focus moves.
    private func warmFocusedCard() async {
        guard let focusedCard, let row = rows[id: focusedCard.rowID] else { return }
        switch row.kind {
        case .poster:
            guard focusedCard.index < min(row.items.count, rowDisplayLimit) else { return }
        case .continueStyle:
            guard focusedCard.index < row.items.count else { return }
        }
        await HeroArtwork.warm(
            for: row.items[focusedCard.index],
            client: appState.client,
            userID: appState.currentUser?.id,
            serverKey: appState.activeProfile?.serverURL.absoluteString ?? "",
            mirror: appState.mirror
        )
    }

    /// The last card needs this extra trailing room in its focus frame so its
    /// right edge keeps the same screen margin as the first card on the left.
    private var rowEdgeInset: CGFloat {
        HomeRowLayoutPolicy.rowEdgeInset(screenOrigin: screenOrigin, leadingInset: leadingInset)
    }

    private func rail<Content: View>(
        rowID: String,
        guardRowID: String?,
        guardHeight: CGFloat,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        let activeGuardRowID = releasedGuardRowID == guardRowID ? nil : guardRowID
        let isFirstCardFocused = focusedCard == HomeCardFocus(rowID: rowID, index: 0)
        return HomeRowRail(isFirstCardFocused: isFirstCardFocused, reduceMotion: reduceMotion) {
            HStack(alignment: .top, spacing: railSpacing) {
                // The guard scrolls with the row, so it only catches a left swipe from
                // the first card and never steals focus while the row is scrolled.
                if let activeGuardRowID {
                    focusGuardButton(rowID: activeGuardRowID, height: guardHeight)
                }
                content()
            }
            .padding(.leading, railLeadingInset(guardRowID: activeGuardRowID))
            .padding(.trailing, trailingInset)
            .padding(.vertical, LayoutSpacing.medium)
        }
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

// MARK: - Row views

extension HomeRowsView {
    @ViewBuilder
    private func rowView(_ row: HomeRow) -> some View {
        // Each row fills one page in the lower control zone, anchored to the bottom.
        VStack(alignment: .leading, spacing: rowTitleSpacing(for: row.kind)) {
            if !row.title.isEmpty {
                Text(row.title)
                    .font(.rowHeading)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.leading, leadingInset)
                    .padding(.trailing, trailingInset)
                    .modifier(HomeRowTitleOffsetModifier(
                        rowID: row.id, isActive: focusedCard?.rowID == row.id, titleOffset: activeRowTitleOffset
                    ))
            }

            switch row.kind {
            case .poster:
                posterRow(row)
            case .continueStyle:
                continueRow(row)
            }
        }
        .padding(.bottom, LayoutSpacing.snug)
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerRelativeFrame(.vertical, alignment: .bottom)
        .coordinateSpace(.named(HomeRowPageSpace.name(for: row.id)))
    }

    private func rowTitleSpacing(for kind: HomeRowKind) -> CGFloat {
        switch kind {
        case .poster:
            return HomeRowLayoutPolicy.posterTitleSpacing(
                baseSpacing: LayoutSpacing.snug,
                posterHeight: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio,
                continueHeight: PelagicaTheme.continueWatchingWidth / PelagicaTheme.landscapeAspectRatio,
                focusScale: PelagicaTheme.cardFocusScale
            )
        case .continueStyle:
            return LayoutSpacing.snug
        }
    }

    private func posterRow(_ row: HomeRow) -> some View {
        let route = seeAllRoute(for: row)
        let shownCount = min(row.items.count, rowDisplayLimit)
        let guardRowID = HomeRowLayoutPolicy.usesLeadingFocusGuard(for: row.kind) ? row.id : nil
        return rail(
            rowID: row.id,
            guardRowID: guardRowID,
            guardHeight: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
        ) {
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
        rail(
            rowID: row.id,
            guardRowID: HomeRowLayoutPolicy.usesLeadingFocusGuard(for: row.kind) ? row.id : nil,
            guardHeight: PelagicaTheme.continueWatchingWidth / PelagicaTheme.landscapeAspectRatio
        ) {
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

    private func focusGuardButton(rowID: String, height: CGFloat) -> some View {
        Button {} label: { Color.clear.frame(width: LayoutSpacing.hairline, height: height) }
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
