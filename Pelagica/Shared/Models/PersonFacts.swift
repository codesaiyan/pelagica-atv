//
//  PersonFacts.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Builds the born, died and birth-place facts for a person.
nonisolated enum PersonFacts {
    struct Fact: Equatable, Sendable {
        let label: String
        let value: String
    }

    static func facts(
        for person: BaseItemDto,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Fact] {
        var facts: [Fact] = []

        if let birth = person.premiereDate {
            var value = birth.formatted(date: .long, time: .omitted)
            if person.endDate == nil, let age = years(from: birth, to: now, calendar: calendar) {
                value += " (\(age))"
            }
            facts.append(Fact(label: Strings.Item.born, value: value))
        }

        if let death = person.endDate {
            var value = death.formatted(date: .long, time: .omitted)
            if let birth = person.premiereDate,
               let age = years(from: birth, to: death, calendar: calendar) {
                value += " (\(age))"
            }
            facts.append(Fact(label: Strings.Item.died, value: value))
        }

        if let place = person.productionLocations?.first, !place.isEmpty {
            facts.append(Fact(label: Strings.Item.birthPlace, value: place))
        }

        return facts
    }

    private static func years(from start: Date, to end: Date, calendar: Calendar) -> Int? {
        calendar.dateComponents([.year], from: start, to: end).year
    }
}
