//
//  DetailVersionLabels.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

enum DetailVersionLabels {
    /// Row titles use a shared technical label, unless the server
    /// names the versions differently.
    static func labels(for versions: [MediaSourceInfo]) -> [String] {
        let titles = versions.map { version -> String? in
            let trimmed = version.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed?.isEmpty == false ? trimmed : nil
        }
        let usesTitles = Set(titles.compactMap { $0 }).count >= 2
        var labels = zip(versions, titles).map { version, title in
            usesTitles ? (title ?? version.detailTechnicalLabel) : version.detailTechnicalLabel
        }
        let counts = Dictionary(labels.map { ($0, 1) }, uniquingKeysWith: +)
        labels = zip(labels, versions).map { label, version in
            guard counts[label, default: 0] > 1 else { return label }
            let suffix = version.detailVersionDetailLabel
            return suffix.isEmpty ? label : "\(label) · \(suffix)"
        }
        return labels
    }

    static func label(for version: MediaSourceInfo, among versions: [MediaSourceInfo]) -> String {
        guard let index = versions.firstIndex(where: { $0.id == version.id }) else {
            return version.detailTechnicalLabel
        }
        let labels = labels(for: versions)
        guard labels.indices.contains(index) else { return version.detailTechnicalLabel }
        return labels[index]
    }

    /// The part of the version name that tells it apart from the other versions.
    static func distinguishingLabel(
        for version: MediaSourceInfo,
        among versions: [MediaSourceInfo]
    ) -> String {
        let named = versions.map { DetailVersionNameWords($0.name) }
        let own = DetailVersionNameWords(version.name)
        let sharesItsName = zip(versions, named).contains { other, words in
            other.id != version.id && words.matches(own)
        }
        if !sharesItsName,
           let tail = own.slice(
               droppingLeading: DetailVersionNameWords.commonPrefixLength(named),
               trailing: DetailVersionNameWords.commonSuffixLength(named)
           ) {
            return tail
        }

        let specs: [(MediaSourceInfo) -> String?] = [\.versionResolution, \.versionCodec, \.versionSize]
        let differing = specs.compactMap { spec -> String? in
            guard Set(versions.map(spec)).count > 1 else { return nil }
            return spec(version)
        }
        return differing.isEmpty ? version.versionLabel : differing.joined(separator: " · ")
    }
}

/// A version name as its words, with each word's range kept so the label can be cut from the
/// name as written.
private struct DetailVersionNameWords {
    private static let separators = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: ".-_()[]{}"))
    private static let brackets: [Character: Character] = [")": "(", "]": "[", "}": "{"]

    let text: String
    let ranges: [Range<String.Index>]

    init(_ name: String?) {
        text = name ?? ""
        var ranges: [Range<String.Index>] = []
        var start: String.Index?
        for index in text.indices {
            let isSeparator = text[index].unicodeScalars.allSatisfy { Self.separators.contains($0) }
                && !Self.isDecimalPoint(at: index, in: text)
            if isSeparator {
                if let wordStart = start { ranges.append(wordStart..<index) }
                start = nil
            } else if start == nil {
                start = index
            }
        }
        if let wordStart = start { ranges.append(wordStart..<text.endIndex) }
        self.ranges = ranges
    }

    /// A dot between two single digits is a channel layout, not a word break.
    private static func isDecimalPoint(at index: String.Index, in text: String) -> Bool {
        guard text[index] == ".", index > text.startIndex else { return false }
        let before = text[..<index].reversed().prefix { $0.isNumber }.count
        let after = text[text.index(after: index)...].prefix { $0.isNumber }.count
        return before == 1 && after == 1
    }

    private func word(_ index: Int) -> Substring {
        text[ranges[index]]
    }

    private static func same(_ lhs: Substring, _ rhs: Substring) -> Bool {
        lhs.caseInsensitiveCompare(rhs) == .orderedSame
    }

    func matches(_ other: DetailVersionNameWords) -> Bool {
        ranges.count == other.ranges.count
            && ranges.indices.allSatisfy { Self.same(word($0), other.word($0)) }
    }

    static func commonPrefixLength(_ all: [DetailVersionNameWords]) -> Int {
        guard let first = all.first else { return 0 }
        let limit = all.map(\.ranges.count).min() ?? 0
        var count = 0
        while count < limit, all.allSatisfy({ same($0.word(count), first.word(count)) }) {
            count += 1
        }
        return count
    }

    static func commonSuffixLength(_ all: [DetailVersionNameWords]) -> Int {
        guard let first = all.first else { return 0 }
        let prefix = commonPrefixLength(all)
        let limit = all.map { $0.ranges.count - prefix }.min() ?? 0
        var count = 0
        while count < limit, all.allSatisfy({
            same($0.word($0.ranges.count - 1 - count), first.word(first.ranges.count - 1 - count))
        }) {
            count += 1
        }
        return count
    }

    /// The words between the shared start and end, without brackets that lost their partner.
    func slice(droppingLeading leading: Int, trailing: Int) -> String? {
        let last = ranges.count - 1 - trailing
        guard leading <= last else { return nil }
        let cut = text[ranges[leading].lowerBound..<ranges[last].upperBound]

        var unmatched = Set<Int>()
        var open: [(Character, Int)] = []
        for (offset, character) in cut.enumerated() {
            if "([{".contains(character) {
                open.append((character, offset))
            } else if let opener = Self.brackets[character] {
                if open.last?.0 == opener {
                    open.removeLast()
                } else {
                    unmatched.insert(offset)
                }
            }
        }
        unmatched.formUnion(open.map(\.1))

        let kept = String(cut.enumerated().filter { !unmatched.contains($0.offset) }.map(\.element))
        let label = kept.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return label.isEmpty ? nil : label
    }
}
