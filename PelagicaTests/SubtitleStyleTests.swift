import CoreGraphics
import Foundation
import Testing
@testable import Pelagica

@MainActor
struct SubtitleStyleTests {
    @Test func testDefaults() {
        let style = SubtitleStyle.default
        #expect(style.textSize == .normal)
        #expect(style.font == .standard)
        #expect(style.isBold)
        #expect(style.textColor == .white)
        #expect(style.edge == .outlineAndShadow)
        #expect(style.background == .none)
    }

    @Test func testDecodeInvalidValuesFallsBackToDefaults() throws {
        let json = Data(#"{"textSize":"huge","font":"comic","isBold":false,"background":"solid"}"#.utf8)
        let style = try JSONDecoder().decode(SubtitleStyle.self, from: json)
        #expect(style.textSize == .normal)
        #expect(style.font == .standard)
        #expect(!style.isBold)
        #expect(style.textColor == .white)
        #expect(style.edge == .outlineAndShadow)
        #expect(style.background == .none)
    }

    @Test func testEncodeDecodeRoundTrip() throws {
        var style = SubtitleStyle()
        style.textSize = .large
        style.font = .serif
        style.isBold = false
        style.textColor = .yellow
        style.edge = .outline
        style.background = .translucent
        let data = try JSONEncoder().encode(style)
        let decoded = try JSONDecoder().decode(SubtitleStyle.self, from: data)
        #expect(decoded == style)
    }

    @Test func testPointSizes() {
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
            #expect(style.pointSize == pointSize)
        }
    }

    @Test func testShadowRadius() {
        let expected: [SubtitleStyle.Edge: CGFloat] = [
            .none: 0,
            .outline: 2,
            .dropShadow: 5,
            .outlineAndShadow: 3
        ]
        for (edge, radius) in expected {
            var style = SubtitleStyle()
            style.edge = edge
            #expect(style.shadowRadius == radius)
        }
    }
}
