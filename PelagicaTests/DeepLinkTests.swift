import Foundation
import Testing
@testable import Pelagica

@MainActor
struct DeepLinkTests {
    @Test func testHomeLink() throws {
        #expect(try link("pelagica://home") == .tab(.home))
    }

    @Test func testLibraryLinksOpenHome() throws {
        #expect(try link("pelagica://library") == .tab(.home))
        #expect(try link("pelagica://libraries") == .tab(.home))
    }

    @Test func testSettingsLink() throws {
        #expect(try link("pelagica://settings") == .tab(.settings))
    }

    @Test func testEmptySearchLinkOpensSearchTab() throws {
        #expect(try link("pelagica://search") == .tab(.search))
        #expect(try link("pelagica://search?q=") == .tab(.search))
    }

    @Test func testSearchLinkKeepsQuery() throws {
        #expect(try link("pelagica://search?q=alien") == .search("alien"))
    }

    @Test func testItemPlayPersonAndLibraryLinks() throws {
        #expect(try link("pelagica://item/abc") == .item(id: "abc"))
        #expect(try link("pelagica://play/abc") == .play(id: "abc"))
        #expect(try link("pelagica://person/abc") == .person(id: "abc"))
        #expect(try link("pelagica://library/abc") == .library(id: "abc"))
    }

    @Test func testSchemeAndHostAreCaseInsensitive() throws {
        #expect(try link("PELAGICA://ITEM/abc") == .item(id: "abc"))
    }

    @Test func testInvalidLinksReturnNil() throws {
        #expect(try link("https://item/abc") == nil)
        #expect(try link("pelagica://item") == nil)
        #expect(try link("pelagica://unknown") == nil)
    }

    private func link(_ string: String) throws -> DeepLink? {
        let url = try #require(URL(string: string))
        return DeepLink(url: url)
    }
}
