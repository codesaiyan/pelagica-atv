import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Person facts")
struct PersonFactsTests {
    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func date(year: Int, month: Int = 1, day: Int = 1) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    @Test func livingPersonShowsAgeFromPassedNow() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.premiereDate = date(year: 2000)
        let facts = PersonFacts.facts(
            for: person,
            now: date(year: 2026, month: 6),
            calendar: utcCalendar
        )
        #expect(facts.count == 1)
        #expect(facts[0].label == Strings.Item.born)
        #expect(facts[0].value.hasSuffix(" (26)"))
    }

    @Test func deceasedPersonShowsLifespan() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.premiereDate = date(year: 1950)
        person.endDate = date(year: 2020)
        person.productionLocations = ["London"]
        let facts = PersonFacts.facts(for: person, now: date(year: 2026), calendar: utcCalendar)

        #expect(facts.map(\.label) == [Strings.Item.born, Strings.Item.died, Strings.Item.birthPlace])
        #expect(!facts[0].value.contains(" ("))
        #expect(facts[1].value.hasSuffix(" (70)"))
        #expect(facts[2].value == "London")
    }

    @Test func personWithoutDetailsHasNoFacts() {
        let person = BaseItemDto(id: "person", name: "Person", type: .person)
        #expect(PersonFacts.facts(for: person).isEmpty)
    }
}
