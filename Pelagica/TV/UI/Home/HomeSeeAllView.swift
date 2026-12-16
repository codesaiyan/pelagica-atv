//
//  HomeSeeAllView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// The 11th card of a home row that has more than 10 titles.
/// Same poster shape as an `ItemCard`, so it lines up with the card next to it.
struct HomeSeeAllCard<Route: Hashable>: View {
    let route: Route

    private let cornerRadius: CGFloat = 16

    var body: some View {
        // Same stack and spacing as `ItemCard`, so the poster and the total height match.
        VStack(alignment: .leading, spacing: 25) {
            // The button covers the poster only, so no card background shows under it.
            NavigationLink(value: route) {
                ZStack {
                    Color.white.opacity(0.06)

                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            }
            .buttonStyle(.card)

            // Keeps the two text lines of `ItemCard` as empty space.
            VStack(alignment: .leading, spacing: 10) {
                Text(" ")
                    .font(.system(size: 20, weight: .medium))
                    .lineLimit(1)

                Text(" ")
                    .font(.system(size: 20, weight: .medium))
                    .lineLimit(1)
            }
            .opacity(0)
        }
    }
}

/// Route for the "See All" card on a home row.
struct HomeSeeAllRoute: Hashable {
    let title: String
    let libraryID: String
    /// Raw value, since `CollectionType` is not `Hashable`.
    let collectionType: String
}

/// Shows every title of a home row as a grid, 6 cards per row.
struct HomeSeeAllView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigation: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale
    @StateObject private var model: LibraryItemsModel

    private let title: String

    init(route: HomeSeeAllRoute) {
        title = route.title
        _model = StateObject(wrappedValue: LibraryItemsModel(
            query: .library(id: route.libraryID, collectionType: CollectionType(rawValue: route.collectionType))
        ))
    }

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 60)
                    .padding(.bottom, 32)

                TVPosterGrid(
                    items: model.items,
                    isLoadingMore: model.isLoadingMore,
                    prefetchThreshold: model.prefetchThreshold,
                    client: appState.client,
                    displayScale: displayScale,
                    onSelect: { navigation.openItem($0) },
                    onDisplay: { model.loadMoreIfNeeded(current: $0) }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            model.bind(appState: appState)
            // Same request as the home row: no sort, and the same file filter.
            model.locationTypes = [.fileSystem]
            await model.reload()
        }
    }
}
