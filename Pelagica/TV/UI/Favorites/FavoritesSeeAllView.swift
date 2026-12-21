//
//  FavoritesSeeAllView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import LazyState
import SwiftUI

/// Every favorite of one type as a grid, using the same SwiftUI poster cards as Home.
struct FavoritesSeeAllView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigation
    @Environment(\.displayScale) private var displayScale
    @LazyState private var model: LibraryItemsModel

    private let title: String

    init(route: FavoritesSeeAllRoute) {
        title = route.title
        _model = LazyState {
            LibraryItemsModel(
                query: .favorites(type: BaseItemKind(rawValue: route.type) ?? .movie)
            )
        }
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
                        onDisplay: { _, index in model.loadMoreIfNeeded(at: index) },
                        focusesFirstCard: true
                    )
                    .scrollClipDisabled()
                    .padding(.bottom, LayoutSpacing.page)
                }
            }
        }
        .task {
            model.bind(appState: appState)
            model.displayScale = displayScale
            await model.reload()
        }
        .onDisappear {
            model.cancelLoading()
        }
    }

}
