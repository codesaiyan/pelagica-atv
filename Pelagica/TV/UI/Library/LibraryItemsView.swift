//
//  LibraryItemsView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import LazyState
import SwiftUI

struct LibraryItemsView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale
    let title: String
    let emptyMessage: String
    let isFilterable: Bool

    @LazyState private var model: LibraryItemsModel

    init(library: BaseItemDto) {
        title = library.name ?? Strings.Item.unknownLibrary
        emptyMessage = Strings.Library.noItemsDescription
        _model = LazyState {
            LibraryItemsModel(
                query: .library(id: library.id, collectionType: library.collectionType)
            )
        }
        isFilterable = library.collectionType == .movies || library.collectionType == .tvshows
    }

    var body: some View {
        @Bindable var model = model
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                HStack(spacing: LayoutSpacing.section) {
                    Text(title)
                        .font(.screenTitle)
                        .foregroundStyle(.white)

                    Spacer()

                    if isFilterable {
                        LibraryFilterMenu(watchFilter: $model.watchFilter)
                    }
                }
                .padding(.top, LayoutSpacing.page)
                .padding(.bottom, LayoutSpacing.large)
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
                        .padding(.bottom, LayoutSpacing.page)
                    }
                }
            }
        }
        .task(id: model.queryKey) {
            model.bind(appState: appState)
            model.displayScale = displayScale
            await model.reload()
        }
        .onChange(of: appState.remoteControl.isPlaying) { _, isPlaying in
            model.setPlayerActive(isPlaying)
        }
        .onDisappear {
            model.cancelLoading()
        }
    }
}

#Preview {
    LibraryItemsView(library: BaseItemDto(name: "Movies"))
        .environment(AppState())
}
