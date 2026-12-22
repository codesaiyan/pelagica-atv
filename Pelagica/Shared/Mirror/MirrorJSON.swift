//
//  MirrorJSON.swift
//  Pelagica
//

import Foundation
import GRDB
import JellyfinAPI

/// JSON used for the DTO blob. Dates use the same ISO 8601 rules as JellyfinAPI,
/// so an encode/decode round trip keeps the model unchanged.
nonisolated enum MirrorJSON {
    private static let utc = TimeZone(secondsFromGMT: 0) ?? .gmt
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: utc)
    private static let wholeSeconds = Date.ISO8601FormatStyle(timeZone: utc)
    private static let decodingStyles = [
        fractional,
        wholeSeconds,
        fractional.year().month().day().time(includingFractionalSeconds: true),
        wholeSeconds.year().month().day().time(includingFractionalSeconds: false)
    ]

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .custom { date, encoder in
            let milliseconds = (date.timeIntervalSince1970 * 1000 + 0.5).rounded(.down)
            let reference = milliseconds - Date.timeIntervalBetween1970AndReferenceDate * 1000
            let representable = Date(timeIntervalSinceReferenceDate: (reference / 1000).nextUp)
            var container = encoder.singleValueContainer()
            try container.encode(fractional.format(representable))
        }
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            let suffix = string.suffix(3)
            let normalized = suffix.first == "+" || suffix.first == "-" ? string + ":00" : string
            for style in decodingStyles {
                if let match = normalized.wholeMatch(of: style) {
                    return match.output
                }
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid Jellyfin date: \(string)")
        }
        return decoder
    }

    static func encode(_ item: BaseItemDto, using encoder: JSONEncoder? = nil) throws -> Data {
        try (encoder ?? makeEncoder()).encode(item)
    }

    static func decode(_ data: Data, using decoder: JSONDecoder? = nil) throws -> BaseItemDto {
        try (decoder ?? makeDecoder()).decode(BaseItemDto.self, from: data)
    }
}
