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
        ZStack {
            PelagicaBackground()

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 24) {
                    Text(title)
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.white)

                    Spacer()

                    if isFilterable {
                        filterMenu
                    }
                }
                .padding(.top, 60)
                .padding(.bottom, 32)
                .focusSection()

                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.secondary)
                } else if model.items.isEmpty {
                    emptyState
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

    private var filterMenu: some View {
        @Bindable var model = model
        return Menu {
            Picker(Strings.Library.filter, selection: $model.watchFilter) {
                Label(Strings.Live.filterAll, systemImage: "square.grid.2x2").tag(LibraryItemsModel.WatchFilter.all)
                Label(
                    Strings.Library.filterUnwatched,
                    systemImage: "circle"
                ).tag(LibraryItemsModel.WatchFilter.unwatched)
                Label(
                    Strings.Library.filterInProgress,
                    systemImage: "circle.lefthalf.filled"
                ).tag(LibraryItemsModel.WatchFilter.inProgress)
                Label(
                    Strings.Library.filterWatched,
                    systemImage: "checkmark.circle.fill"
                ).tag(LibraryItemsModel.WatchFilter.watched)
            }
        } label: {
            Label(
                Strings.Library.filter,
                systemImage: model.watchFilter == .all
                    ? "line.3.horizontal.decrease.circle"
                    : "line.3.horizontal.decrease.circle.fill"
            )
        }
    }

    private var emptyState: some View {
        VStack(spacing: 24) {
            Image(systemName: "film.stack")
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.3))

            Text(Strings.Library.noItemsTitle)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)

            Text(emptyMessage)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)

            Button {
                dismiss()
            } label: {
                Text(Strings.Common.back)
                    .font(.system(size: 20, weight: .medium))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.card)
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }
}

#Preview {
    LibraryItemsView(library: BaseItemDto(name: "Movies"))
        .environment(AppState())
}
