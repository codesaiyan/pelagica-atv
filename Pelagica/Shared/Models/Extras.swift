//
//  Extras.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

enum Extras {
    private static let typeOrder: [ExtraType] = [
        .behindTheScenes,
        .featurette,
        .interview,
        .deletedScene,
        .scene,
        .clip,
        .short,
        .sample,
        .unknown,
    ]

    static func sorted(_ extras: [BaseItemDto]) -> [BaseItemDto] {
        extras
            .filter { $0.id != nil }
            .sorted { lhs, rhs in
                let lhsRank = rank(lhs.extraType), rhsRank = rank(rhs.extraType)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                let lhsName = lhs.sortName ?? lhs.name ?? ""
                let rhsName = rhs.sortName ?? rhs.name ?? ""
                return lhsName.localizedStandardCompare(rhsName) == .orderedAscending
            }
    }

    static func detailText(for extra: BaseItemDto) -> String {
        var parts: [String] = []
        if let type = extra.extraType {
            parts.append(i18n.t("item:extra_type_\(type.rawValue)"))
        }
        if let ticks = extra.runTimeTicks, ticks > 0 {
            let minutes = max(1, Int(Double(ticks) / 600_000_000))
            parts.append("\(minutes)m")
        }
        return parts.joined(separator: " · ")
    }

    private static func rank(_ type: ExtraType?) -> Int {
        type.flatMap { typeOrder.firstIndex(of: $0) } ?? typeOrder.count
    }
}

extension ItemImages {
    static func extra(_ extra: BaseItemDto, parent: BaseItemDto) -> Source? {
        if extra.imageTags?["Primary"] != nil { return primary(extra) }
        return backdrop(parent) ?? landscape(extra)
    }
}
