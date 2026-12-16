//
//  ItemDetailSimilarSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailSimilarSection: View {
    let items: [BaseItemDto]
    let namespace: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(Strings.Item.moreLikeThis)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
                .padding(.leading, 90)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: PelagicaTheme.cardSpacing) {
                    ForEach(items, id: \.id) { item in
                        ItemCard(item: item)
                            .prefersDefaultFocus(item.id == items.first?.id, in: namespace)
                    }
                }
                .padding(.horizontal, 90)
            }
            .scrollClipDisabled()
        }
        .focusScope(namespace)
        .focusSection()
    }
}
