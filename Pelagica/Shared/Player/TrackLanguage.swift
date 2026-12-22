//
//  TrackLanguage.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// The app shows English audio and subtitle tracks. A track with no language tag stays, because
/// there is no metadata that says it is not English.
nonisolated enum TrackLanguage {
    static func isEnglish(language: String?) -> Bool {
        guard let language = language?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !language.isEmpty, language != "und" else { return true }
        return language == "en" || language == "eng"
            || language.hasPrefix("en-") || language.hasPrefix("eng-")
    }

    static func englishAudio(in streams: [MediaStream]) -> [MediaStream] {
        streams.filter { $0.type == .audio && isEnglish(language: $0.language) }
    }

    static func englishSubtitles(in streams: [MediaStream]) -> [MediaStream] {
        streams.filter { $0.type == .subtitle && isEnglish(language: $0.language) }
    }
}
