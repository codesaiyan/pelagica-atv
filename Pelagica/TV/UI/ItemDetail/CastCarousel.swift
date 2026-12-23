//
//  CastCarousel.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct CastCarousel: View {
    let cast: [DetailCastMember]
    let entryTarget: ItemDetailBody.EntryTarget?
    let entryRequest: Int
    let onSelectPerson: (DetailCastMember) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: .portrait)) {
                ForEach(cast) { member in
                    DetailCastCard(
                        member: member,
                        focusRequest: entryTarget == .cast(member.id) ? entryRequest : 0,
                        onSelect: member.personID != nil ? { onSelectPerson(member) } : nil
                    )
                }
            }
            .padding(.vertical, LayoutMetrics.railVerticalInset)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }
}
