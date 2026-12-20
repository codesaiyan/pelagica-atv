//
//  SearchTabView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct SearchTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(TabNavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @State private var model = SearchModel()

    var body: some View {
        @Bindable var navigationCoordinator = navigationCoordinator
        @Bindable var model = model
        NavigationStack(path: $navigationCoordinator.searchPath) {
            ZStack {
                PelagicaBackground()

                if let errorMessage = model.errorMessage {
                    ScrollView {
                        Text(errorMessage)
                            .foregroundStyle(.secondary)
                            .padding(60)
                    }
                } else if model.hasNoResults {
                    if isQueryEmpty {
                        ScrollView {
                            SearchEmptyState(
                                icon: "magnifyingglass",
                                title: Strings.Search.prompt,
                                message: Strings.Search.promptHint
                            )
                            .focusSection()
                            .padding(60)
                        }
                    } else if model.isLoading {
                        ScrollView {
                            PosterGrid(
                                items: [],
                                isLoadingMore: true,
                                prefetchThreshold: 12,
                                client: appState.client,
                                displayScale: displayScale,
                                onSelect: { _ in },
                                onDisplay: { _, _ in }
                            )
                            .padding(.horizontal, 60)
                            .padding(.top, 60)
                        }
                    } else {
                        ScrollView {
                            SearchEmptyState(
                                icon: "magnifyingglass",
                                title: Strings.Search.noResults,
                                message: Strings.Search.noResultsDescription
                            )
                            .focusSection()
                            .padding(60)
                        }
                    }
                } else if !model.results.isEmpty {
                    ScrollView {
                        PosterGrid(
                            items: model.results,
                            isLoadingMore: false,
                            prefetchThreshold: 0,
                            client: appState.client,
                            displayScale: displayScale,
                            onSelect: { navigationCoordinator.openItem($0) },
                            onDisplay: { _, _ in }
                        )
                        .scrollClipDisabled()
                        .padding(.horizontal, 60)
                        .padding(.top, 60)
                        .padding(.bottom, 60)
                    }
                }
            }
            .pelagicaDestinations()
            .searchable(text: $model.query, prompt: Strings.Common.search)
        }
        .onDisappear { navigationCoordinator.searchPath = NavigationPath() }
        .task(id: model.query) {
            model.bind(appState: appState)
            await model.search()
        }
    }

    private var isQueryEmpty: Bool {
        model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

#Preview {
    SearchTabView()
}
