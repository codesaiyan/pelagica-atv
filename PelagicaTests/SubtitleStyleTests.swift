import XCTest
@testable import Pelagica

@MainActor
final class SubtitleStyleTests: XCTestCase {
    func testDefaults() {
        let style = SubtitleStyle.default
        XCTAssertEqual(style.textSize, .normal)
        XCTAssertEqual(style.font, .standard)
        XCTAssertTrue(style.isBold)
        XCTAssertEqual(style.textColor, .white)
        XCTAssertEqual(style.edge, .outlineAndShadow)
        XCTAssertEqual(style.background, .none)
    }

    func testDecodeInvalidValuesFallsBackToDefaults() throws {
        let json = Data(#"{"textSize":"huge","font":"comic","isBold":false,"background":"solid"}"#.utf8)
        let style = try JSONDecoder().decode(SubtitleStyle.self, from: json)
        XCTAssertEqual(style.textSize, .normal)
        XCTAssertEqual(style.font, .standard)
        XCTAssertFalse(style.isBold)
        XCTAssertEqual(style.textColor, .white)
        XCTAssertEqual(style.edge, .outlineAndShadow)
        XCTAssertEqual(style.background, .none)
    }

    func testEncodeDecodeRoundTrip() throws {
        var style = SubtitleStyle()
        style.textSize = .large
        style.font = .serif
        style.isBold = false
        style.textColor = .yellow
        style.edge = .outline
        style.background = .translucent
        let data = try JSONEncoder().encode(style)
        let decoded = try JSONDecoder().decode(SubtitleStyle.self, from: data)
        XCTAssertEqual(decoded, style)
    }

    func testPointSizes() {
        let expected: [SubtitleStyle.TextSize: CGFloat] = [
            .smaller: 34,
            .small: 40,
            .normal: 46,
            .large: 54,
            .larger: 62,
            .extraLarge: 72
        ]
        for (size, pointSize) in expected {
            var style = SubtitleStyle()
            style.textSize = size
            XCTAssertEqual(style.pointSize, pointSize)
        }
    }

    func testShadowRadius() {
        let expected: [SubtitleStyle.Edge: CGFloat] = [
            .none: 0,
            .outline: 2,
            .dropShadow: 5,
            .outlineAndShadow: 3
        ]
        for (edge, radius) in expected {
            var style = SubtitleStyle()
            style.edge = edge
            XCTAssertEqual(style.shadowRadius, radius)
        }
    }
}
