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

struct HomeCardFocus: Hashable {
    let rowID: String
    let index: Int
}

@MainActor
private final class HomeCardCenters {
    private var centers: [HomeCardFocus: CGFloat] = [:]

    func center(for id: HomeCardFocus) -> CGFloat? {
        centers[id]
    }

    func setCenter(_ center: CGFloat, for id: HomeCardFocus) {
        centers[id] = center
    }
}

private struct HomeCardCenterRecorder: ViewModifier {
    let id: HomeCardFocus
    let centers: HomeCardCenters

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).midX
        } action: { center in
            centers.setCenter(center, for: id)
        }
    }
}

struct HomeRowsView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(HomeFocusModel.self) private var focusModel
    @Environment(\.displayScale) private var displayScale
    @State private var focusPrefetcher = ImagePrefetcher(destination: .memoryCache)
    @FocusState private var focusedCard: HomeCardFocus?
    @State private var lastFocusedCard: HomeCardFocus?
    @State private var cardCenters = HomeCardCenters()

    let rows: IdentifiedArrayOf<HomeRow>
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    let rowSnapping: RowSnapping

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
        .snapsToRows(rowSnapping)
        .onChange(of: focusedCard) { _, newCard in
            handleFocusedCardChange(to: newCard)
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
        return rail {
            ForEach(row.items.prefix(rowDisplayLimit).enumerated(), id: \.element.id) { index, item in
                let focusID = HomeCardFocus(rowID: row.id, index: index)
                PosterCard(
                    item: item,
                    client: appState.client,
                    displayScale: displayScale,
                    onFocus: { handleFocus($0) },
                    onSelect: { navigationCoordinator.openItem($0) },
                    homeFocus: $focusedCard,
                    homeFocusID: focusID
                )
                .modifier(HomeCardCenterRecorder(id: focusID, centers: cardCenters))
            }
            if let route {
                let focusID = HomeCardFocus(rowID: row.id, index: shownCount)
                SeeAllCard(
                    action: { navigationCoordinator.homePath.append(route) },
                    homeFocus: $focusedCard,
                    homeFocusID: focusID
                )
                .modifier(HomeCardCenterRecorder(id: focusID, centers: cardCenters))
            }
        }
    }

    private func continueRow(_ row: HomeRow) -> some View {
        rail {
            ForEach(row.items.enumerated(), id: \.element.id) { index, item in
                let focusID = HomeCardFocus(rowID: row.id, index: index)
                HomeLandscapeCard(
                    item: item,
                    client: appState.client,
                    displayScale: displayScale,
                    onFocus: { handleFocus($0) },
                    onSelect: { navigationCoordinator.openItem($0) },
                    homeFocus: $focusedCard,
                    homeFocusID: focusID
                )
                .modifier(HomeCardCenterRecorder(id: focusID, centers: cardCenters))
            }
        }
    }

    private func handleFocusedCardChange(to newCard: HomeCardFocus?) {
        guard let newCard else {
            lastFocusedCard = nil
            return
        }
        guard let previous = lastFocusedCard, previous.rowID != newCard.rowID else {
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
        guard let row = rows.first(where: { $0.id == rowID }) else { return 0 }
        switch row.kind {
        case .poster:
            let shownCount = min(row.items.count, rowDisplayLimit)
            return shownCount + (seeAllRoute(for: row) == nil ? 0 : 1)
        case .continueStyle:
            return row.items.count
        }
    }

    private func handleFocus(_ item: BaseItemDto) {
        prefetchHeroArtwork(for: item)
        focusModel.focus(item)
    }

    private func prefetchHeroArtwork(for item: BaseItemDto) {
        let requests = HomeHeroArtwork.prefetchRequests(for: [item], client: appState.client)
        focusPrefetcher.stopPrefetching()
        guard !requests.isEmpty else { return }
        focusPrefetcher.priority = .high
        focusPrefetcher.startPrefetching(with: requests)
    }

    private func rail<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                content()
            }
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .padding(.vertical, LayoutSpacing.medium)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }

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
