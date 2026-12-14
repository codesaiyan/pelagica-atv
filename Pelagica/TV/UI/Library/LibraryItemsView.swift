//
//  LibraryItemsView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct LibraryItemsView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    let title: String
    let emptyMessage: String
    let isFilterable: Bool

    @StateObject private var model: LibraryItemsModel

    init(library: BaseItemDto) {
        title = library.name ?? Strings.Item.unknownLibrary
        emptyMessage = Strings.Library.noItemsDescription
        _model = StateObject(wrappedValue: LibraryItemsModel(query: .library(id: library.id, collectionType: library.collectionType)))
        isFilterable = library.collectionType == .movies || library.collectionType == .tvshows
    }

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 280), spacing: 40)] }

    var body: some View {
        ZStack {
            PelagicaBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    HStack(spacing: 24) {
                        Text(title)
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(.white)

                        Spacer()

                        if isFilterable {
                            filterMenu
                        }
                    }
                    .focusSection()

                    if let errorMessage = model.errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.secondary)
                    } else if (model.items.isEmpty){
                        emptyState
                    } else {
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
                        .focusSection()
                    }
                }
                .padding(60)
            }
        }
        .task(id: model.queryKey) {
            model.bind(appState: appState)
            await model.reload()
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker(Strings.Library.filter, selection: $model.watchFilter) {
                Label(Strings.Live.filterAll, systemImage: "square.grid.2x2").tag(LibraryItemsModel.WatchFilter.all)
                Label(Strings.Library.filterUnwatched, systemImage: "circle").tag(LibraryItemsModel.WatchFilter.unwatched)
                Label(Strings.Library.filterInProgress, systemImage: "circle.lefthalf.filled").tag(LibraryItemsModel.WatchFilter.inProgress)
                Label(Strings.Library.filterWatched, systemImage: "checkmark.circle.fill").tag(LibraryItemsModel.WatchFilter.watched)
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
        .environmentObject(AppState())
}
