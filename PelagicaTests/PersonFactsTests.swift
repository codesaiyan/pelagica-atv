import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@Suite("Person facts")
struct PersonFactsTests {
    private let fixedLocale = Locale(identifier: "en_US_POSIX")

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func date(year: Int, month: Int = 1, day: Int = 1) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    private func facts(
        for person: BaseItemDto,
        now: Date? = nil,
        calendar: Calendar? = nil
    ) -> [PersonFacts.Fact] {
        PersonFacts.facts(
            for: person,
            now: now ?? date(year: 2026),
            calendar: calendar ?? utcCalendar,
            locale: fixedLocale
        )
    }

    @Test func livingPersonShowsAgeFromPassedNow() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.premiereDate = date(year: 2000)
        let facts = facts(for: person, now: date(year: 2026, month: 6))
        #expect(facts.count == 1)
        #expect(facts[0].label == Strings.Item.born)
        #expect(facts[0].value.hasSuffix(" (26)"))
    }

    @Test func deceasedPersonShowsLifespan() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.premiereDate = date(year: 1950)
        person.endDate = date(year: 2020)
        person.productionLocations = ["London"]
        let facts = facts(for: person)

        #expect(facts.map(\.label) == [Strings.Item.born, Strings.Item.died, Strings.Item.birthPlace])
        #expect(!facts[0].value.contains(" ("))
        #expect(facts[1].value.hasSuffix(" (70)"))
        #expect(facts[2].value == "London")
    }

    @Test func deathWithoutBirthShowsOnlyDeath() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.endDate = date(year: 2020)
        person.productionLocations = ["", "London"]
        let facts = facts(for: person)
        #expect(facts.map(\.label) == [Strings.Item.died])
        #expect(!facts[0].value.contains(" ("))
    }

    @Test func missingOrEmptyBirthPlaceIsSkipped() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.premiereDate = date(year: 2000)
        person.productionLocations = []
        #expect(facts(for: person).count == 1)

        person.productionLocations = ["", "London"]
        #expect(facts(for: person).count == 1)

        person.productionLocations = ["London", "Paris"]
        let facts = facts(for: person)
        #expect(facts.count == 2)
        #expect(facts[1].value == "London")
    }

    @Test func birthPlaceOnlyStillShowsPlace() {
        var person = BaseItemDto(id: "person", name: "Person", type: .person)
        person.productionLocations = ["Paris"]
        let facts = facts(for: person)
        #expect(facts.map(\.label) == [Strings.Item.birthPlace])
        #expect(facts.first?.value == "Paris")
    }

    @Test func personWithoutDetailsHasNoFacts() {
        let person = BaseItemDto(id: "person", name: "Person", type: .person)
        #expect(facts(for: person).isEmpty)
    }
}
