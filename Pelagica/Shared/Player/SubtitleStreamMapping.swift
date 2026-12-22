//
//  SubtitleStreamMapping.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Stable identity of a subtitle stream across a server renumbering.
nonisolated struct SubtitleStreamSignature: Hashable, Sendable {
    let language: String?
    let codec: String?
    let title: String?
    let displayTitle: String?
    let isExternal: Bool
    let isForced: Bool

    init(_ stream: MediaStream) {
        language = stream.language?.lowercased()
        codec = stream.codec?.lowercased()
        title = stream.title
        displayTitle = stream.displayTitle
        isExternal = stream.isExternal == true
        isForced = stream.isForced == true
    }
}

/// Pure rules for secondary subtitle candidates, conflicts and renumbered streams.
nonisolated enum SubtitleStreamMapping {
    static let bitmapSubtitleCodecs: Set<String> = [
        "pgssub", "pgs", "hdmv_pgs_subtitle", "dvbsub", "dvb_sub", "dvb_subtitle",
        "dvdsub", "dvd_sub", "dvd_subtitle", "vobsub", "xsub"
    ]

    static func isBitmap(_ stream: MediaStream) -> Bool {
        bitmapSubtitleCodecs.contains(stream.codec?.lowercased() ?? "")
    }

    /// Text tracks only, never bitmap, never the current primary.
    static func candidates(streams: [MediaStream], primaryIndex: Int?) -> [MediaStream] {
        streams.filter { stream in
            stream.index != primaryIndex && isText(stream)
        }
    }

    static func isText(_ stream: MediaStream) -> Bool {
        guard !isBitmap(stream) else { return false }
        return stream.isTextSubtitleStream != false
    }

    /// A secondary selection is valid only while it exists, is text, and is not the primary.
    static func resolvedSecondary(
        selected: Int?,
        streams: [MediaStream],
        primaryIndex: Int?
    ) -> Int? {
        guard
            let selected,
            selected != primaryIndex,
            let stream = streams.first(where: { $0.index == selected }),
            isText(stream)
        else { return nil }
        return selected
    }

    static func externalSignatures(in streams: [MediaStream]) -> [SubtitleStreamSignature] {
        streams.filter { $0.isExternal == true }.map(SubtitleStreamSignature.init)
    }

    /// The external stream that is new in `after`: the first one whose signature occurs more often
    /// than in `before`. Works whichever way Jellyfin orders the externals.
    static func newlyAttached(
        before: [SubtitleStreamSignature],
        after: [MediaStream]
    ) -> MediaStream? {
        var remaining = before.reduce(into: [SubtitleStreamSignature: Int]()) { $0[$1, default: 0] += 1 }
        for stream in after where stream.isExternal == true {
            let signature = SubtitleStreamSignature(stream)
            if let left = remaining[signature], left > 0 {
                remaining[signature] = left - 1
            } else {
                return stream
            }
        }
        return nil
    }

    /// Where the stream that carried `index` in `old` sits in `new`: the same kind of stream,
    /// counted by occurrence so two identical files keep their order.
    static func remappedIndex(
        _ index: Int?,
        old: [MediaStream],
        new: [MediaStream]
    ) -> Int? {
        guard let index, let target = old.first(where: { $0.index == index }) else { return nil }
        let targetKey = SubtitleStreamSignature(target)
        let ordinal = old.prefix { $0.index != index }
            .filter { SubtitleStreamSignature($0) == targetKey }
            .count
        let matches = new.filter { SubtitleStreamSignature($0) == targetKey }
        guard matches.indices.contains(ordinal) else { return nil }
        return matches[ordinal].index
    }
}
