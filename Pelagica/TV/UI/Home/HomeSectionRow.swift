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
    /// Horizontal inset for the heading and cards.
    var horizontalInset: CGFloat = PelagicaTheme.screenInset
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isLoadingTitle {
                SkeletonView()
                    .frame(width: 220, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, horizontalInset)
            } else if !title.isEmpty {
                Text(title)
                    .font(.system(size: PelagicaTheme.rowHeadingSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, horizontalInset)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: PelagicaTheme.cardSpacing) {
                    content()
                }
                .padding(.horizontal, horizontalInset)
                .padding(.vertical, 16)
            }
            .scrollClipDisabled()
        }
    }
}
