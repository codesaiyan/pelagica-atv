//
//  SearchResultMapping.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// Pure search query normalization and search-hint card mapping.
nonisolated enum SearchResultMapping {
    static func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func cardItems(from hints: [SearchHint]) -> [BaseItemDto] {
        hints.map(cardItem(for:))
    }

    static func cardItem(for hint: SearchHint) -> BaseItemDto {
        cardItem(
            id: hint.itemID ?? hint.id,
            imageTag: hint.primaryImageTag,
            name: hint.name,
            productionYear: hint.productionYear,
            type: hint.type
        )
    }

    static func cardItem(
        id: String?,
        imageTag: String?,
        name: String?,
        productionYear: Int?,
        type: BaseItemKind?
    ) -> BaseItemDto {
        BaseItemDto(
            id: id,
            imageTags: imageTag.map { ["Primary": $0] },
            name: name,
            productionYear: productionYear,
            type: type
        )
    }
}
