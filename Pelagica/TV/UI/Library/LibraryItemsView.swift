//
//  LibraryItemsView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct LibraryItemsView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    let title: String
    let emptyMessage: String
    let isFilterable: Bool

    @State private var model: LibraryItemsModel

    init(library: BaseItemDto) {
        title = library.name ?? Strings.Item.unknownLibrary
        emptyMessage = Strings.Library.noItemsDescription
        _model = State(
            wrappedValue: LibraryItemsModel(
                query: .library(id: library.id, collectionType: library.collectionType)
            )
        )
        isFilterable = library.collectionType == .movies || library.collectionType == .tvshows
    }

    var body: some View {
        @Bindable var model = model
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 24) {
                    Text(title)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    Spacer()

                    if isFilterable {
                        LibraryFilterMenu(watchFilter: $model.watchFilter)
                    }
                }
                .padding(.top, 60)
                .padding(.bottom, 32)
                .focusSection()

                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.secondary)
                } else if model.items.isEmpty {
                    LibraryEmptyState(emptyMessage: emptyMessage) {
                        dismiss()
                    }
                } else {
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
                        .padding(.bottom, 60)
                    }
                }
            }
        }
        .task(id: model.queryKey) {
            model.bind(appState: appState)
            model.displayScale = displayScale
            await model.reload()
        }
    }
}

#Preview {
    LibraryItemsView(library: BaseItemDto(name: "Movies"))
        .environment(AppState())
}
