//
//  HomeSeeAllView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

/// Route for the "See All" card on a home row.
struct HomeSeeAllRoute: Hashable {
    let title: String
    let libraryID: String
    /// Raw value, since `CollectionType` is not `Hashable`.
    let collectionType: String
}

/// Shows every title of a home row as a grid, 6 cards per row.
struct HomeSeeAllView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigation
    @Environment(\.displayScale) private var displayScale
    @State private var model: LibraryItemsModel

    private let title: String

    init(route: HomeSeeAllRoute) {
        title = route.title
        _model = State(wrappedValue: LibraryItemsModel(
            query: .library(id: route.libraryID, collectionType: CollectionType(rawValue: route.collectionType))
        ))
    }

    var body: some View {
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                Text(title)
                    .font(.screenTitle)
                    .foregroundStyle(.white)
                    .padding(.top, LayoutSpacing.page)
                    .padding(.bottom, LayoutSpacing.large)

                ScrollView {
                    PosterGrid(
                        items: model.items,
                        isLoadingMore: model.isLoadingMore,
                        prefetchThreshold: model.prefetchThreshold,
                        client: appState.client,
                        displayScale: displayScale,
                        onSelect: { navigation.openItem($0) },
                        onDisplay: { _, index in model.loadMoreIfNeeded(at: index) }
                    )
                    .scrollClipDisabled()
                    .padding(.bottom, LayoutSpacing.page)
                }
            }
        }
        .task {
            model.bind(appState: appState)
            model.displayScale = displayScale
            // Same request as the home row: no sort, and the same file filter.
            model.locationTypes = [.fileSystem]
            await model.reload()
        }
    }
}
