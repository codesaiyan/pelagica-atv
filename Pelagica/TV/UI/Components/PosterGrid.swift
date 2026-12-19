//
//  PosterGrid.swift
//  Pelagica
//
//  SwiftUI poster grid using the same PosterCard as Home.
//

import JellyfinAPI
import SwiftUI

struct PosterGrid: View {
    let items: [BaseItemDto]
    var isLoadingMore: Bool = false
    var prefetchThreshold: Int = 0
    let client: JellyfinClient?
    let displayScale: CGFloat
    var detailText: (BaseItemDto) -> String = { item in
        item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
    }
    let onSelect: (BaseItemDto) -> Void
    var onDisplay: (BaseItemDto, Int) -> Void = { _, _ in }

    var body: some View {
        LazyVGrid(
            columns: [
                GridItem(
                    .adaptive(
                        minimum: PelagicaTheme.posterWidth,
                        maximum: PelagicaTheme.posterWidth
                    ),
                    spacing: PelagicaTheme.cardSpacing,
                    alignment: .top
                )
            ],
            alignment: .leading,
            spacing: 60
        ) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                PosterCard(
                    item: item,
                    subtitle: detailText(item),
                    client: client,
                    displayScale: displayScale,
                    onFocus: { _ in },
                    onSelect: onSelect
                )
                .onAppear {
                    onDisplay(item, index)
                }
            }
            if isLoadingMore {
                ForEach(0..<max(prefetchThreshold, 1), id: \.self) { _ in
                    PosterSkeletonCard()
                }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

private struct PosterSkeletonCard: View {
    var body: some View {
        RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
            .fill(Color.white.opacity(0.06))
            .frame(
                width: PelagicaTheme.posterWidth,
                height: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
            )
    }
}
