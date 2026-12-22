//
//  SubtitleSearchLanguages.swift
//  Pelagica
//

import Foundation

/// Language row for in-player subtitle search: ISO 639-2/B codes, with Chinese split into
/// Simplified and Traditional entries.
nonisolated enum SubtitleSearchLanguages {
    struct Choice: Identifiable, Equatable, Sendable {
        let code: String
        let short: String
        var id: String { code }
    }

    /// ISO 639-2/T codes (`Locale` output) mapped to the bibliographic codes Jellyfin uses.
    private static let alpha3TtoB: [String: String] = [
        "deu": "ger", "fra": "fre", "ces": "cze", "nld": "dut",
        "ell": "gre", "ron": "rum", "zho": "chi"
    ]

    private static let traditionalChineseSearchCode = "zh-tw"

    private static let baseChoices: [Choice] = [
        Choice(code: "ara", short: "AR"),
        Choice(code: "chi", short: "ZH"),
        Choice(code: "cze", short: "CS"),
        Choice(code: "dan", short: "DA"),
        Choice(code: "dut", short: "NL"),
        Choice(code: "eng", short: "EN"),
        Choice(code: "fin", short: "FI"),
        Choice(code: "fre", short: "FR"),
        Choice(code: "ger", short: "DE"),
        Choice(code: "gre", short: "EL"),
        Choice(code: "heb", short: "HE"),
        Choice(code: "hin", short: "HI"),
        Choice(code: "hun", short: "HU"),
        Choice(code: "ind", short: "ID"),
        Choice(code: "ita", short: "IT"),
        Choice(code: "jpn", short: "JA"),
        Choice(code: "kor", short: "KO"),
        Choice(code: "nor", short: "NO"),
        Choice(code: "pol", short: "PL"),
        Choice(code: "por", short: "PT"),
        Choice(code: "rum", short: "RO"),
        Choice(code: "rus", short: "RU"),
        Choice(code: "spa", short: "ES"),
        Choice(code: "swe", short: "SV"),
        Choice(code: "tha", short: "TH"),
        Choice(code: "tur", short: "TR"),
        Choice(code: "ukr", short: "UK"),
        Choice(code: "vie", short: "VI")
    ]

    /// Jellyfin turns `chi` into `zh`, and the subtitle provider reads `zh` as Simplified Chinese,
    /// so Traditional Chinese gets its own entry. `zh-tw` reaches the provider as is.
    static let choices: [Choice] = baseChoices.flatMap { choice -> [Choice] in
        guard choice.code == "chi" else { return [choice] }
        return [
            Choice(code: "chi", short: "ZH-CN"),
            Choice(code: traditionalChineseSearchCode, short: "ZH-TW")
        ]
    }

    static func index(of code: String) -> Int {
        choices.firstIndex { $0.code == code } ?? 0
    }

    /// Preferred subtitle language, else device language, else English. Chinese on a device set to
    /// Traditional Chinese starts on the Traditional entry.
    static func seed(preferred: String?, locale: Locale) -> String {
        let deviceCode = locale.language.languageCode?.identifier(.alpha3)
            .map { alpha3TtoB[$0] ?? $0 }
        let seed = preferred ?? deviceCode ?? "eng"
        guard seed == "chi", deviceCode == "chi" else { return seed }
        return isTraditionalChinese(locale) ? traditionalChineseSearchCode : seed
    }

    private static func isTraditionalChinese(_ locale: Locale) -> Bool {
        // A named script wins: zh-Hans-HK is Simplified in Hong Kong. The region only decides
        // when the locale names no script.
        if let script = locale.language.script?.identifier {
            return script == "Hant"
        }
        return ["TW", "HK", "MO"].contains(locale.region?.identifier ?? "")
    }
}
