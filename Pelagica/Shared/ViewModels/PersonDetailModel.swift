//
//  PersonDetailModel.swift
//  Pelagica
//

import Combine
import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI

@MainActor
final class PersonDetailModel: ObservableObject {
    struct Fact {
        let label: String
        let value: String
    }

    let route: PersonDetailRoute

    @Published private(set) var person: BaseItemDto?
    @Published private(set) var filmography: IdentifiedArrayOf<BaseItemDto> = []
    @Published private(set) var isLoadingFilmography = true

    private var appState: AppState?

    init(route: PersonDetailRoute) {
        self.route = route
    }

    func bind(appState: AppState) {
        self.appState = appState
    }

    func load() async {
        await loadPerson()
        await loadFilmography()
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

    var facts: [Fact] {
        guard let person else { return [] }
        var facts: [Fact] = []

        if let birth = person.premiereDate {
            var value = birth.formatted(date: .long, time: .omitted)
            if person.endDate == nil, let age = years(from: birth, to: .now) {
                value += " (\(age))"
            }
            facts.append(Fact(label: Strings.Item.born, value: value))
        }

        if let death = person.endDate {
            var value = death.formatted(date: .long, time: .omitted)
            if let birth = person.premiereDate, let age = years(from: birth, to: death) {
                value += " (\(age))"
            }
            facts.append(Fact(label: Strings.Item.died, value: value))
        }

        if let place = person.productionLocations?.first, !place.isEmpty {
            facts.append(Fact(label: Strings.Item.birthPlace, value: place))
        }

        return facts
    }

    private func years(from start: Date, to end: Date) -> Int? {
        Calendar.current.dateComponents([.year], from: start, to: end).year
    }

    func portraitURL(width: Int, height: Int) -> URL? {
        guard let client = appState?.client,
              let tag = person?.imageTags?["Primary"] else { return nil }
        let request = Paths.getItemImage(
            itemID: route.id,
            imageType: ImageType.primary.rawValue,
            parameters: .init(fillWidth: width, fillHeight: height, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }

    // MARK: - Data loading

    private func loadPerson() async {
        guard let client = appState?.client else { return }
        do {
            person = try await client.send(Paths.getItem(itemID: route.id, userID: appState?.currentUser?.id)).value
        } catch {
            // The name from the route is enough to render the page.
        }
    }

    private func loadFilmography() async {
        defer { isLoadingFilmography = false }
        guard let client = appState?.client else { return }
        do {
            // The cards draw the poster only, and none of them shows watched state.
            let result = try await client.send(Paths.getItems(parameters: .init(
                userID: appState?.currentUser?.id,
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
