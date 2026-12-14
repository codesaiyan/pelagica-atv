//
//  HomeTabView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct HomeTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale

    @StateObject private var model = HomeModel()

    var body: some View {
        NavigationStack(path: $navigationCoordinator.homePath) {
            GeometryReader { proxy in
                ZStack {
                    PelagicaBackground()

                    if model.isLoadingConfig {
                        ProgressView()
                            .tint(.white)
                    } else {
                        ScrollViewReader { scrollProxy in
                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 30) {
                                    if model.serverUnreachable {
                                        Text("The server is not answering. Some rows are missing.")
                                            .font(.system(size: 24, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 60)
                                    }

                                    if model.hasMediaBarSection {
                                        Group {
                                            if model.mediaBarItems.isEmpty {
                                                SkeletonView()
                                            } else {
                                                HomeMediaBar(
                                                    items: model.mediaBarItems,
                                                    showFavoriteButton: model.mediaBarShowFavoriteButton,
                                                    onButtonFocused: {
                                                        withAnimation {
                                                            scrollProxy.scrollTo(Self.topScrollAnchor, anchor: .top)
                                                        }
                                                    }
                                                )
                                            }
                                        }
                                        .frame(height: proxy.size.height * 0.82)
                                        .focusSection()
                                        .id(Self.topScrollAnchor)

                                        Color.clear.frame(height: 40)
                                    }

                                    ForEach(model.slots) { slot in
                                        if slot.isLoading {
                                            loadingRow(kind: slot.skeletonKind, title: slot.title)
                                                .focusSection()
                                        } else {
                                            ForEach(slot.rows) { row in
                                                if !row.isEmpty {
                                                    rowView(for: row)
                                                        .focusSection()
                                                        .onAppear { warmNextRow(after: row) }
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(.top, model.hasMediaBarSection ? 0 : 60)
                                .padding(.bottom, 60)
                            }
                        }
                    }
                }
            }
            .ignoresSafeArea(edges: model.hasMediaBarSection ? [.top, .horizontal] : [])
            .pelagicaDestinations()
            .navigationDestination(for: HomeSeeAllRoute.self) { route in
                HomeSeeAllView(route: route)
            }
        }
        .onDisappear { navigationCoordinator.homePath = NavigationPath() }
        .task {
            model.bind(appState: appState)
            await model.loadHome()
        }
        .onChange(of: appState.watchStateVersion) {
            Task { await model.refreshProgressRows() }
        }
    }

    private static let topScrollAnchor = "homeTop"
    /// The row shows this many titles, then a "See All" card.
    private static let rowDisplayLimit = 10

    /// The rows on screen, in order, so a row can name the one below it.
    private var displayRows: [HomeRow] {
        model.slots.flatMap(\.rows).filter { !$0.isEmpty }
    }

    /// Warms the row below the one that just appeared, so a scroll down draws at once. Cards in
    /// a row share one width, so the URL the prefetcher builds is the one the cards will ask for.
    private func warmNextRow(after row: HomeRow) {
        guard
            let index = displayRows.firstIndex(where: { $0.id == row.id }),
            index + 1 < displayRows.count,
            let client = appState.client
        else { return }
        let next = displayRows[index + 1]
        guard case .poster = next.kind else { return }

        let pixelWidth = Int((280 * displayScale).rounded())
        ArtworkPrefetcher.warm(
            items: Array(next.items.prefix(Self.rowDisplayLimit)),
            client: client,
            pixelWidth: pixelWidth,
            pixelHeight: Int((Double(pixelWidth) / (2.0 / 3.0)).rounded()),
            isPlayerActive: appState.remoteControl.isPlaying
        )
    }

    private func loadingRow(kind: HomeSlot.SkeletonKind, title: String?) -> some View {
        HomeSectionRow(title: title ?? "", isLoadingTitle: title == nil) {
            ForEach(0..<5, id: \.self) { _ in
                switch kind {
                case .poster:
                    SkeletonView()
                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .frame(width: 280)
                case .landscape:
                    SkeletonView()
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .frame(width: 420)
                }
            }
        }
    }

    @ViewBuilder
    private func rowView(for row: HomeRow) -> some View {
        switch row.kind {
        case .poster(let detailText):
            HomeSectionRow(title: row.title) {
                ForEach(row.items.prefix(Self.rowDisplayLimit), id: \.self) { item in
                    ItemCard(item: item, detailText: detailText)
                        .frame(width: 280)
                }

                // The row asks for one extra title, so more than the shown count means there is more.
                if row.items.count > Self.rowDisplayLimit,
                   let libraryID = row.libraryID, let collectionType = row.collectionType {
                    HomeSeeAllCard(route: HomeSeeAllRoute(
                        title: row.title,
                        libraryID: libraryID,
                        collectionType: collectionType.rawValue
                    ))
                    .frame(width: 280)
                }
            }

        case .continueStyle(let titleLine, let detailLines):
            HomeSectionRow(title: row.title) {
                ForEach(row.items.indices, id: \.self) { index in
                    let item = row.items[index]
                    ContinueWatchingCard(
                        item: item,
                        titleText: HomeModel.titleLineText(for: item, titleLine: titleLine),
                        detailText: HomeModel.detailLineText(for: item, lines: detailLines)
                    )
                    .frame(width: 420)
                }
            }

        }
    }
}

#Preview {
    HomeTabView()
        .environmentObject(AppState())
}
