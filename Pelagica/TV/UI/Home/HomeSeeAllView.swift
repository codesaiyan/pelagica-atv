//
//  HomeSeeAllView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// The 11th card of a home row that has more than 10 titles.
/// Same poster shape as an `ItemCard`, so it lines up with the card next to it.
struct HomeSeeAllCard: View {
    let route: HomeSeeAllRoute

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
    @StateObject private var model: LibraryItemsModel

    private let title: String
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 40), count: 6)

    init(route: HomeSeeAllRoute) {
        title = route.title
        _model = StateObject(wrappedValue: LibraryItemsModel(
            query: .library(id: route.libraryID, collectionType: CollectionType(rawValue: route.collectionType))
        ))
    }

    var body: some View {
        ZStack {
            PelagicaBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text(title)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    LazyVGrid(columns: columns, spacing: 60) {
                        ForEach(model.items) { item in
                            ItemCard(item: item)
                                .onAppear { model.loadMoreIfNeeded(current: item) }
                        }

                        if model.isLoadingMore {
                            ForEach(0..<model.prefetchThreshold, id: \.self) { _ in
                                SkeletonView()
                                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                }
                .padding(60)
            }
        }
        .task {
            model.bind(appState: appState)
            // Same request as the home row: no sort, and the same file filter.
            model.usesServerOrder = true
            model.locationTypes = [.fileSystem]
            await model.reload()
        }
    }
}
