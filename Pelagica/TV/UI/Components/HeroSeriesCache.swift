//
//  HeroSeriesCache.swift
//  Pelagica
//

import JellyfinAPI

@MainActor
enum HeroSeriesCache {
    static let limit = 100
    private(set) static var items: [String: BaseItemDto] = [:]
    private static var order: [String] = []

    static func item(for key: String) -> BaseItemDto? {
        items[key]
    }

    static func store(_ item: BaseItemDto, for key: String) {
        if items[key] == nil {
            if order.count >= limit, let oldest = order.first {
                order.removeFirst()
                items.removeValue(forKey: oldest)
            }
            order.append(key)
        }
        items[key] = item
    }

    static func removeAll() {
        items.removeAll()
        order.removeAll()
    }
}
