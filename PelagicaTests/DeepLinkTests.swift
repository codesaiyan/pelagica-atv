import XCTest
@testable import Pelagica

@MainActor
final class DeepLinkTests: XCTestCase {
    func testHomeLink() throws {
        XCTAssertEqual(try link("pelagica://home"), .tab(.home))
    }

    func testLibraryLinksOpenHome() throws {
        XCTAssertEqual(try link("pelagica://library"), .tab(.home))
        XCTAssertEqual(try link("pelagica://libraries"), .tab(.home))
    }

    func testSettingsLink() throws {
        XCTAssertEqual(try link("pelagica://settings"), .tab(.settings))
    }

    func testEmptySearchLinkOpensSearchTab() throws {
        XCTAssertEqual(try link("pelagica://search"), .tab(.search))
        XCTAssertEqual(try link("pelagica://search?q="), .tab(.search))
    }

    func testSearchLinkKeepsQuery() throws {
        XCTAssertEqual(try link("pelagica://search?q=alien"), .search("alien"))
    }

    func testItemPlayPersonAndLibraryLinks() throws {
        XCTAssertEqual(try link("pelagica://item/abc"), .item(id: "abc"))
        XCTAssertEqual(try link("pelagica://play/abc"), .play(id: "abc"))
        XCTAssertEqual(try link("pelagica://person/abc"), .person(id: "abc"))
        XCTAssertEqual(try link("pelagica://library/abc"), .library(id: "abc"))
    }

    func testSchemeAndHostAreCaseInsensitive() throws {
        XCTAssertEqual(try link("PELAGICA://ITEM/abc"), .item(id: "abc"))
    }

    func testInvalidLinksReturnNil() throws {
        XCTAssertNil(try link("https://item/abc"))
        XCTAssertNil(try link("pelagica://item"))
        XCTAssertNil(try link("pelagica://unknown"))
    }

    private func link(_ string: String) throws -> DeepLink? {
        let url = try XCTUnwrap(URL(string: string))
        return DeepLink(url: url)
    }
}
