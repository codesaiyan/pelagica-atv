//
//  SearchTabView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct SearchTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    
    @Namespace private var namespace
    @FocusState private var isGridFocused: Bool
    
    @StateObject private var model = SearchModel()

    private let columns = [GridItem(.adaptive(minimum: 280), spacing: 40)]

    var body: some View {
        NavigationStack(path: $navigationCoordinator.searchPath) {
            ZStack {
                PelagicaBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        if let errorMessage = model.errorMessage {
                            Text(errorMessage)
                                .foregroundStyle(.secondary)
                        } else if model.hasNoResults {
                            if isQueryEmpty {
                                searchPrompt
                                    .focusSection()
                            } else if model.isLoading {
                                LazyVGrid(columns: columns, spacing: 60) {
                                    ForEach(0..<10, id: \.self) { _ in
                                        SkeletonView()
                                            .aspectRatio(2.0 / 3.0, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: 16))
                                    }
                                }
                                .focusSection()
                            } else {
                                noResultsState
                                    .focusSection()
                            }
                        } else {
                            if !model.results.isEmpty {
                                AdaptiveGridLayout(minimumItemWidth: 280) {
                                    ForEach(model.results.indices, id: \.self) { index in
                                        ItemCard(item: model.results[index], detailText: Self.yearText)
                                            .prefersDefaultFocus(index == 0, in: namespace)
                                    }
                                }
                                .focusScope(namespace)
                                .focusSection()
                            }
                        }
                    }
                    .padding(60)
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
