//
//  HomeSectionRow.swift
//  Pelagica
//

import SwiftUI

/// A rail of cards under a heading: 30pt bold, tight to its cards,
/// 20pt between cards.
struct HomeSectionRow<Content: View>: View {
    let title: String
    var isLoadingTitle: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isLoadingTitle {
                SkeletonView()
                    .frame(width: 220, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, PelagicaTheme.screenInset)
            } else if !title.isEmpty {
                Text(title)
                    .font(.system(size: PelagicaTheme.rowHeadingSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, PelagicaTheme.screenInset)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: PelagicaTheme.cardSpacing) {
                    content()
                }
                .padding(.horizontal, PelagicaTheme.screenInset)
                .padding(.vertical, 16)
            }
            .scrollClipDisabled()
        }
    }
}
