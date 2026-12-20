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
                            searchPrompt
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
                            noResultsState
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
        .onChange(of: navigationCoordinator.pendingSearchQuery, initial: true) { _, query in
            guard let query else { return }
            model.query = query
            navigationCoordinator.pendingSearchQuery = nil
        }
        .task(id: model.query) {
            model.bind(appState: appState)
            await model.search()
        }
    }

    private var isQueryEmpty: Bool {
        model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Shown while the search box is empty.
    private var searchPrompt: some View {
        VStack(spacing: 24) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.3))

            Text(Strings.Search.prompt)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)

            Text(Strings.Search.promptHint)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }

    /// Shown when a typed search finds nothing.
    private var noResultsState: some View {
        VStack(spacing: 24) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.3))

            Text(Strings.Search.noResults)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)

            Text(Strings.Search.noResultsDescription)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }
}

#Preview {
    SearchTabView()
}
