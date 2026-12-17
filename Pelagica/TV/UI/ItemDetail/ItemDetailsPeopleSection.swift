//
//  ItemDetailCasetAndCrewSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ItemDetailsPeopleSection: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator

    let people: [BaseItemPerson]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(Strings.Item.castAndCrew)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
                .padding(.leading, 90)
            
            TVPeopleShelf(
                people: people,
                horizontalInset: 90,
                client: appState.client,
                onSelect: { person in
                    guard let id = person.id else { return }
                    navigationCoordinator.openPerson(id: id, name: person.name)
                }
            )
            .frame(height: TVPeopleShelfMetrics.height)
            .focusSection()
        }
    }
}
