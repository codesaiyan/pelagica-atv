//
//  LiveTV.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

// MARK: - Filters and sorting

enum LiveTVCategory: String, CaseIterable, Identifiable {
    case all
    case favorites
    case movies
    case series
    case news
    case kids
    case sports

    var id: String { rawValue }

    var title: String { i18n.t("live:filter_\(rawValue)") }

    var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .favorites: return "heart"
        case .movies: return "film"
        case .series: return "tv"
        case .news: return "newspaper"
        case .kids: return "figure.and.child.holdinghands"
        case .sports: return "sportscourt"
        }
    }

    fileprivate func apply(to parameters: inout Paths.GetLiveTvChannelsParameters) {
        switch self {
        case .all: break
        case .favorites: parameters.isFavorite = true
        case .movies: parameters.isMovie = true
        case .series: parameters.isSeries = true
        case .news: parameters.isNews = true
        case .kids: parameters.isKids = true
        case .sports: parameters.isSports = true
        }
    }
}

enum LiveTVSortMode: String, CaseIterable, Identifiable {
    case number
    case name

    var id: String { rawValue }

    var title: String {
        switch self {
        case .number: return i18n.t("live:sort_by_number")
        case .name: return i18n.t("live:sort_by_name")
        }
    }

    static let defaultsKey = "liveTvSortMode"

    static var stored: LiveTVSortMode {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(LiveTVSortMode.init(rawValue:)) ?? .number
    }
}

enum LiveTVSection: String, CaseIterable, Identifiable {
    case onNow
    case channels

    var id: String { rawValue }

    var title: String {
        switch self {
        case .onNow: return i18n.t("live:tab_on_now")
        case .channels: return i18n.t("live:tab_channels")
        }
    }

    var systemImage: String {
        switch self {
        case .onNow: return "dot.radiowaves.left.and.right"
        case .channels: return "list.number"
        }
    }

    static let defaultsKey = "liveTvSection"
}

enum LiveTVChannelOrder {
    /// Splits "5.1", "12-3" or "101" into numeric parts, nil when any part isn't a number.
    private static func numberParts(_ number: String?) -> [Int]? {
        guard let number, !number.isEmpty else { return nil }
        let parts = number.split(whereSeparator: { ".-_ ".contains($0) }).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }
    }

    private static func nameOrder(_ a: BaseItemDto, _ b: BaseItemDto) -> Bool {
        (a.name ?? "").localizedStandardCompare(b.name ?? "") == .orderedAscending
    }

    static func sorted(_ channels: [BaseItemDto], by mode: LiveTVSortMode) -> [BaseItemDto] {
        channels.sorted { a, b in
            if mode == .name { return nameOrder(a, b) }
            switch (numberParts(a.channelDisplayNumber), numberParts(b.channelDisplayNumber)) {
            case let (pa?, pb?):
                for i in 0..<max(pa.count, pb.count) {
                    let left = i < pa.count ? pa[i] : -1
                    let right = i < pb.count ? pb[i] : -1
                    if left != right { return left < right }
                }
                return nameOrder(a, b)
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): return nameOrder(a, b)
            }
        }
    }

    static func filtered(_ channels: [BaseItemDto], searchText: String) -> [BaseItemDto] {
        let term = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !term.isEmpty else { return channels }
        return channels.filter {
            ($0.name?.lowercased().contains(term) ?? false)
                || ($0.channelDisplayNumber?.lowercased().hasPrefix(term) ?? false)
        }
    }
}

// MARK: - Program helpers

enum ProgramCategory {
    case movie, sports, news, kids, series
}

extension BaseItemDto {
    var isLiveChannel: Bool { type == .tvChannel }

    var channelDisplayNumber: String? {
        let value = channelNumber ?? number
        return value?.isEmpty == false ? value : nil
    }

    /// 0...1 while the program is airing, otherwise nil
    func airingProgress(at now: Date) -> Double? {
        guard let startDate, let endDate, endDate > startDate, now >= startDate, now < endDate else { return nil }
        return now.timeIntervalSince(startDate) / endDate.timeIntervalSince(startDate)
    }

    func hasEnded(at now: Date) -> Bool {
        endDate.map { $0 <= now } ?? false
    }

    func minutesLeft(at now: Date) -> Int? {
        guard let endDate else { return nil }
        return max(0, Int((endDate.timeIntervalSince(now) / 60).rounded()))
    }

    var programCategory: ProgramCategory? {
        if isMovie == true { return .movie }
        if isSports == true { return .sports }
        if isNews == true { return .news }
        if isKids == true { return .kids }
        if isSeries == true { return .series }
        return nil
    }

    /// "Season 2 · Episode 4 · Title", nil when the program has none of them
    var programEpisodeInfo: String? {
        var parts: [String] = []
        if let season = parentIndexNumber { parts.append(i18n.t("live:guide_season", ["number": season])) }
        if let episode = indexNumber { parts.append(i18n.t("live:guide_episode", ["number": episode])) }
        if let title = episodeTitle, !title.isEmpty, title != name { parts.append(title) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var programTimeRange: String? {
        guard let startDate, let endDate else { return nil }
        return "\(LiveTVFormat.time(startDate)) – \(LiveTVFormat.time(endDate))"
    }
}

enum LiveTVFormat {
    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute())
    }

    /// Empty for today, otherwise "Tomorrow" or the weekday and date
    static func day(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "" }
        if calendar.isDateInTomorrow(date) { return i18n.t("live:tomorrow") }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

extension ItemImages {
    /// The program's own artwork, falling back to its channel's logo.
    static func program(_ program: BaseItemDto) -> (source: Source, isChannelLogo: Bool)? {
        if let id = program.id, let tag = program.imageTags?["Primary"] {
            return (Source(itemID: id, type: .primary, tag: tag), false)
        }
        if let id = program.id, let tag = program.imageTags?["Thumb"] {
            return (Source(itemID: id, type: .thumb, tag: tag), false)
        }
        if let channelID = program.channelID, let tag = program.channelPrimaryImageTag {
            return (Source(itemID: channelID, type: .primary, tag: tag), true)
        }
        return nil
    }

    static func channelLogo(_ channel: BaseItemDto) -> Source? {
        guard let id = channel.id, let tag = channel.imageTags?["Primary"] else { return nil }
        return Source(itemID: id, type: .primary, tag: tag)
    }
}

/// A program picked for its detail page, with the channel it airs on when known.
struct ProgramSelection: Identifiable {
    let id = UUID()
    let program: BaseItemDto
    var channel: BaseItemDto?
}

// MARK: - Recently watched channels

enum RecentChannels {
    private static let maxCount = 12

    private static func key(userID: String?) -> String {
        "liveTvRecentChannels.\(userID ?? "default")"
    }

    static func ids(userID: String?) -> [String] {
        UserDefaults.standard.stringArray(forKey: key(userID: userID)) ?? []
    }

    static func add(_ channelID: String, userID: String?) {
        let ids = [channelID] + ids(userID: userID).filter { $0 != channelID }
        UserDefaults.standard.set(Array(ids.prefix(maxCount)), forKey: key(userID: userID))
    }
}

// MARK: - API

enum LiveTVAPI {
    private static let channelPageSize = 500
    private static let programBatchSize = 100
    private static let programFields: [ItemFields] = [.overview, .genres]

    /// Whether the user can see a Live TV library on this server.
    static func isAvailable(client: JellyfinClient, userID: String?) async -> Bool {
        guard let views = try? await client.send(Paths.getUserViews()).value else { return false }
        return views.items?.contains { $0.collectionType == .livetv } ?? false
    }

    /// Every channel matching the category, with its current program attached.
    static func channels(client: JellyfinClient, userID: String?, category: LiveTVCategory = .all) async throws -> [BaseItemDto] {
        var items: [BaseItemDto] = []
        while true {
            var parameters = Paths.GetLiveTvChannelsParameters(
                userID: userID,
                startIndex: items.count,
                limit: channelPageSize,
                enableImages: true,
                imageTypeLimit: 1,
                enableUserData: true,
                isAddCurrentProgram: true
            )
            category.apply(to: &parameters)
            let result = try await client.send(Paths.getLiveTvChannels(parameters: parameters)).value
            let page = result.items ?? []
            items += page
            if page.isEmpty || items.count >= (result.totalRecordCount ?? 0) { break }
        }
        return items
    }

    /// Programs on the given channels overlapping `start..<end`, grouped by channel and sorted by start.
    static func programs(
        client: JellyfinClient,
        userID: String?,
        channelIDs: [String],
        start: Date,
        end: Date
    ) async throws -> [String: [BaseItemDto]] {
        let batches = stride(from: 0, to: channelIDs.count, by: programBatchSize).map {
            Array(channelIDs[$0..<min($0 + programBatchSize, channelIDs.count)])
        }
        let programs = try await withThrowingTaskGroup(of: [BaseItemDto].self) { group in
            for batch in batches {
                group.addTask {
                    let body = GetProgramsDto(
                        channelIDs: batch,
                        enableImages: true,
                        enableTotalRecordCount: false,
                        enableUserData: false,
                        fields: programFields,
                        imageTypeLimit: 1,
                        maxStartDate: end,
                        minEndDate: start,
                        sortBy: [.startDate],
                        userID: userID
                    )
                    return try await client.send(Paths.getPrograms(body)).value.items ?? []
                }
            }
            var all: [BaseItemDto] = []
            for try await batch in group { all += batch }
            return all
        }

        var byChannel: [String: [BaseItemDto]] = [:]
        var seen = Set<String>()
        for program in programs {
            guard let channelID = program.channelID, program.startDate != nil, program.endDate != nil else { continue }
            if let id = program.id, !seen.insert(id).inserted { continue }
            byChannel[channelID, default: []].append(program)
        }
        for key in byChannel.keys {
            byChannel[key]?.sort { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
        }
        return byChannel
    }

    struct RecommendedQuery: Hashable {
        var isAiring: Bool?
        var hasAired: Bool?
        var isMovie: Bool?
        var isSports: Bool?
        var isNews: Bool?
        var isKids: Bool?
    }

    static func recommendedPrograms(client: JellyfinClient, userID: String?, query: RecommendedQuery, limit: Int = 24) async throws -> [BaseItemDto] {
        let parameters = Paths.GetRecommendedProgramsParameters(
            userID: userID,
            limit: limit,
            isAiring: query.isAiring,
            hasAired: query.hasAired,
            isMovie: query.isMovie,
            isNews: query.isNews,
            isKids: query.isKids,
            isSports: query.isSports,
            enableImages: true,
            imageTypeLimit: 1,
            fields: programFields + [.channelInfo],
            enableUserData: false
        )
        return try await client.send(Paths.getRecommendedPrograms(parameters: parameters)).value.items ?? []
    }

    static func setFavorite(_ isFavorite: Bool, channelID: String, client: JellyfinClient, userID: String?) async throws {
        if isFavorite {
            _ = try await client.send(Paths.markFavoriteItem(itemID: channelID, userID: userID))
        } else {
            _ = try await client.send(Paths.unmarkFavoriteItem(itemID: channelID, userID: userID))
        }
    }
}
