//
//  SearchTabView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct SearchTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @StateObject private var model = SearchModel()

    var body: some View {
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
                            detailText: Self.yearText,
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

    /// Search results carry the year only, not a premiere date.
    private static func yearText(_ item: BaseItemDto) -> String {
        item.productionYear.map(String.init) ?? ""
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
