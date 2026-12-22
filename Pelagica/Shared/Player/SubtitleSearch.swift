//
//  SubtitleSearch.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure ordering for remote subtitle search results.
nonisolated enum SubtitleSearch {
    /// Exact hash matches first, then most downloaded first.
    static func sorted(_ results: [RemoteSubtitleInfo]) -> [RemoteSubtitleInfo] {
        results.sorted { lhs, rhs in
            let lhsExact = lhs.isHashMatch == true
            let rhsExact = rhs.isHashMatch == true
            if lhsExact != rhsExact { return lhsExact }
            return (lhs.downloadCount ?? 0) > (rhs.downloadCount ?? 0)
        }
    }
}
