//
//  CastCarousel.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import SwiftUI

struct CastCarousel: View {
    let cast: [DetailCastMember]
    let onSelectPerson: (DetailCastMember) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: LayoutMetrics.railSpacing(for: .portrait)) {
                ForEach(cast) { member in
                    DetailCastCard(
                        member: member,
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
