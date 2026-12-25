//
//  PersonDetailModel.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

@MainActor
@Observable
final class PersonDetailModel {
    let route: PersonDetailRoute

    private(set) var person: BaseItemDto?
    private(set) var filmography: IdentifiedArrayOf<BaseItemDto> = []
    private(set) var isLoadingFilmography = true

    private var appState: AppState?

    init(route: PersonDetailRoute) {
        self.route = route
    }

    func bind(appState: AppState) {
        self.appState = appState
    }

    func load() async {
        async let person: Void = loadPerson()
        async let filmography: Void = loadFilmography()
        _ = await (person, filmography)
    }

    // MARK: - Derived state

    var name: String {
        person?.name ?? route.name ?? Strings.Item.unknownItem
    }

    var hasBiography: Bool {
        person?.overview?.isEmpty == false
    }

    var hasNoPortrait: Bool {
        person != nil && person?.imageTags?["Primary"] == nil
    }

    var facts: [PersonFacts.Fact] {
        guard let person else { return [] }
        return PersonFacts.facts(
            for: person,
            now: Date(),
            calendar: .current,
            locale: .current
        )
    }

    func portraitURL(width: Int, height: Int) -> URL? {
        PersonDetailArtwork.portraitURL(
            for: person,
            personID: route.id,
            client: appState?.client,
            width: width,
            height: height
        )
    }

    // MARK: - Data loading

    private func loadPerson() async {
        guard let client = appState?.client, let userID = appState?.currentUser?.id else { return }
        do {
            person = try await client.send(Paths.userItem(itemID: route.id, userID: userID)).value
        } catch {
            // The name from the route is enough to render the page.
        }
    }

    private func loadFilmography() async {
        defer { isLoadingFilmography = false }
        guard let client = appState?.client, let userID = appState?.currentUser?.id else { return }
        do {
            // The cards draw the poster only, and none of them shows watched state.
            let result = try await client.send(Paths.userItems(userID: userID, parameters: .init(
                isRecursive: true,
                includeItemTypes: [.movie, .series],
                enableUserData: false,
                imageTypeLimit: 1,
                enableImageTypes: [.primary],
                personIDs: [route.id]
            ))).value
            filmography = IdentifiedArray(validItems: result.items ?? [])
        } catch {
            filmography = []
        }
    }
}
