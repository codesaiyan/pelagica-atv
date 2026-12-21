//
//  LiveTVModel.swift
//  Pelagica
//

import Combine
import Foundation
import JellyfinAPI

/// Channels, the guide and the "On Now" rows behind the Live TV tab on both platforms.
@MainActor
final class LiveTVModel: ObservableObject {
    struct ProgramRow: Identifiable {
        let id: String
        let title: String
        let query: LiveTVAPI.RecommendedQuery
    }

    static var programRows: [ProgramRow] {[
        ProgramRow(id: "onNow", title: i18n.t("live:row_on_now"), query: .init(isAiring: true)),
        ProgramRow(id: "startingSoon", title: i18n.t("live:row_starting_soon"), query: .init(isAiring: false, hasAired: false)),
        ProgramRow(id: "movies", title: i18n.t("live:filter_movies"), query: .init(hasAired: false, isMovie: true)),
        ProgramRow(id: "sports", title: i18n.t("live:filter_sports"), query: .init(hasAired: false, isSports: true)),
        ProgramRow(id: "news", title: i18n.t("live:filter_news"), query: .init(hasAired: false, isNews: true)),
        ProgramRow(id: "kids", title: i18n.t("live:filter_kids"), query: .init(hasAired: false, isKids: true)),
    ]}

    /// How far the guide reaches ahead of the current half hour
    static let guideSpan: TimeInterval = 12 * 60 * 60
    static let guideSlot: TimeInterval = 30 * 60

    @Published private(set) var allChannels: [BaseItemDto] = []
    @Published private(set) var isLoadingChannels = true
    @Published private(set) var didFailToLoadChannels = false

    @Published var category: LiveTVCategory = .all {
        didSet { if category != oldValue { Task { await loadCategory() } } }
    }
    @Published var sortMode: LiveTVSortMode = LiveTVSortMode.stored {
        didSet { UserDefaults.standard.set(sortMode.rawValue, forKey: LiveTVSortMode.defaultsKey) }
    }
    @Published var searchText = ""

    /// Channels of the selected category, nil while it's `.all` or still loading
    @Published private(set) var categoryChannels: [BaseItemDto]?
    @Published private(set) var isLoadingCategory = false

    @Published private(set) var programsByChannel: [String: [BaseItemDto]] = [:]
    @Published private(set) var guideStart: Date = LiveTVModel.slotStart(for: .now)
    @Published private(set) var isLoadingGuide = false

    @Published private(set) var rowPrograms: [String: [BaseItemDto]] = [:]
    @Published private(set) var isLoadingRows = true

    @Published private(set) var now = Date()

    private var client: JellyfinClient?
    private var userID: String?
    private var loadedGuideStart: Date?

    var guideEnd: Date { guideStart.addingTimeInterval(Self.guideSpan) }

    static func slotStart(for date: Date) -> Date {
        Date(timeIntervalSince1970: (date.timeIntervalSince1970 / guideSlot).rounded(.down) * guideSlot)
    }

    // MARK: - Derived lists

    /// The channels the Guide and Channels sections show: category, then sort, then search.
    var visibleChannels: [BaseItemDto] {
        let base: [BaseItemDto]
        switch category {
        case .all: base = allChannels
        case .favorites: base = allChannels.filter { $0.userData?.isFavorite == true }
        default: base = categoryChannels ?? []
        }
        return LiveTVChannelOrder.filtered(LiveTVChannelOrder.sorted(base, by: sortMode), searchText: searchText)
    }

    var isLoadingVisibleChannels: Bool {
        isLoadingChannels || (category != .all && category != .favorites && isLoadingCategory)
    }

    var recentChannels: [BaseItemDto] {
        let byID = Dictionary(allChannels.compactMap { channel in channel.id.map { ($0, channel) } }, uniquingKeysWith: { a, _ in a })
        return RecentChannels.ids(userID: userID).compactMap { byID[$0] }
    }

    func programs(for row: ProgramRow) -> [BaseItemDto] {
        (rowPrograms[row.id] ?? []).filter { !$0.hasEnded(at: now) }
    }

    /// The program airing now and the one after it, from the guide data or the channel's own current program.
    func currentAndNext(for channel: BaseItemDto) -> (current: BaseItemDto?, next: BaseItemDto?) {
        let list = channel.id.flatMap { programsByChannel[$0] } ?? []
        if let index = list.firstIndex(where: { $0.airingProgress(at: now) != nil }) {
            return (list[index], list.indices.contains(index + 1) ? list[index + 1] : nil)
        }
        let current = channel.currentProgram.flatMap { $0.hasEnded(at: now) ? nil : $0 }
        let next = list.first { ($0.startDate ?? .distantPast) > now }
        return (current, next)
    }

    // MARK: - Loading

    func configure(client: JellyfinClient?, userID: String?) {
        self.client = client
        self.userID = userID
    }

    func tick() {
        now = .now
        let slot = Self.slotStart(for: now)
        if slot != guideStart {
            guideStart = slot
        }
    }

    func loadChannels() async {
        guard let client else { return }
        if allChannels.isEmpty { isLoadingChannels = true }
        do {
            allChannels = try await LiveTVAPI.channels(client: client, userID: userID)
            didFailToLoadChannels = false
        } catch {
            if allChannels.isEmpty { didFailToLoadChannels = true }
        }
        isLoadingChannels = false
    }

    private func loadCategory() async {
        guard let client else { return }
        let requested = category
        guard requested != .all, requested != .favorites else {
            categoryChannels = nil
            return
        }
        isLoadingCategory = true
        categoryChannels = nil
        let channels = try? await LiveTVAPI.channels(client: client, userID: userID, category: requested)
        guard category == requested else { return }
        categoryChannels = channels ?? []
        isLoadingCategory = false
    }

    /// Loads twelve hours of programs from the current half hour, skipping it when that window is already loaded.
    func loadGuide(force: Bool = false) async {
        guard let client else { return }
        tick()
        let start = guideStart
        guard force || loadedGuideStart != start else { return }
        let channelIDs = allChannels.compactMap(\.id)
        guard !channelIDs.isEmpty else { return }
        isLoadingGuide = programsByChannel.isEmpty
        if let programs = try? await LiveTVAPI.programs(
            client: client,
            userID: userID,
            channelIDs: channelIDs,
            start: start,
            end: start.addingTimeInterval(Self.guideSpan)
        ) {
            programsByChannel = programs
            loadedGuideStart = start
        }
        isLoadingGuide = false
    }

    func loadRows() async {
        guard let client else { return }
        let userID = userID
        let results = await withTaskGroup(of: (String, [BaseItemDto]?).self) { group in
            for row in Self.programRows {
                group.addTask {
                    let programs = try? await LiveTVAPI.recommendedPrograms(client: client, userID: userID, query: row.query)
                    return (row.id, programs)
                }
            }
            var results: [String: [BaseItemDto]] = [:]
            for await (id, programs) in group {
                if let programs { results[id] = programs }
            }
            return results
        }
        rowPrograms.merge(results) { _, new in new }
        isLoadingRows = false
    }

    // MARK: - Favorites

    func isFavorite(_ channel: BaseItemDto) -> Bool {
        guard let id = channel.id else { return false }
        return allChannels.first { $0.id == id }?.userData?.isFavorite ?? channel.userData?.isFavorite ?? false
    }

    func toggleFavorite(_ channel: BaseItemDto) {
        guard let client, let id = channel.id else { return }
        let favorite = !isFavorite(channel)
        setFavoriteLocally(favorite, channelID: id)
        let userID = userID
        Task {
            do {
                try await LiveTVAPI.setFavorite(favorite, channelID: id, client: client, userID: userID)
            } catch {
                setFavoriteLocally(!favorite, channelID: id)
            }
        }
    }

    private func setFavoriteLocally(_ favorite: Bool, channelID: String) {
        func update(_ channels: [BaseItemDto]) -> [BaseItemDto] {
            channels.map { channel in
                guard channel.id == channelID else { return channel }
                var updated = channel
                var userData = updated.userData ?? UserItemDataDto(key: channelID)
                userData.isFavorite = favorite
                updated.userData = userData
                return updated
            }
        }
        allChannels = update(allChannels)
        if let categoryChannels { self.categoryChannels = update(categoryChannels) }
    }
}
