//
//  ItemDetailMedia.swift
//  Pelagica
//
//  Jellyfin item facts, labels, versions, tracks and artwork needed by the
//  ported Strimr tvOS detail page.
//

import Foundation
import Get
import JellyfinAPI

// MARK: - Facts

struct DetailMediaFacts: Equatable {
    var tokens: [String]
    var contentRating: String?

    var isEmpty: Bool {
        tokens.isEmpty && contentRating == nil
    }
}

enum DetailFactsFormatter {
    static func facts(for item: BaseItemDto) -> DetailMediaFacts {
        var tokens: [String] = []

        if item.type == .episode, let episodeLabel = item.detailEpisodeLabel {
            tokens.append(episodeLabel)
        }
        if let year = item.productionYear {
            tokens.append(String(year))
        }
        if item.type == .movie || item.type == .episode || item.detailIsClip,
           let duration = item.detailRunTimeSeconds, duration >= 60 {
            tokens.append(duration.detailDurationText)
        }
        tokens += (item.genres ?? []).prefix(2)

        let rating = item.officialRating?.trimmingCharacters(in: .whitespacesAndNewlines)
        return DetailMediaFacts(
            tokens: tokens,
            contentRating: rating?.isEmpty == false ? rating : nil
        )
    }
}

extension TimeInterval {
    /// "2h 3m" or "45m".
    var detailDurationText: String {
        let minutes = Int(self / 60)
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        if hours > 0 {
            return "\(hours)h \(remainingMinutes)m"
        }
        return "\(remainingMinutes)m"
    }
}

enum RemainingTimeFormatter {
    /// "23 min" without the label.
    static func shortText(duration: TimeInterval?, viewOffset: TimeInterval?) -> String? {
        guard let duration, let viewOffset, viewOffset > 0, duration > viewOffset else { return nil }
        let minutes = max(1, Int(((duration - viewOffset) / 60).rounded()))
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// "23 min left".
    static func text(duration: TimeInterval?, viewOffset: TimeInterval?) -> String? {
        shortText(duration: duration, viewOffset: viewOffset).map { "\($0) left" }
    }
}

extension BaseItemDto {
    var detailPrimaryLabel: String {
        if let seriesName, !seriesName.isEmpty {
            return seriesName
        }
        if let seasonName, !seasonName.isEmpty {
            return seasonName
        }
        return name ?? DetailStrings.noTitle
    }

    /// Series and episodes show the episode or season name under the series title.
    var detailSecondaryLabel: String? {
        switch type {
        case .season, .episode:
            return name
        default:
            return nil
        }
    }

    var detailEpisodeLabel: String? {
        guard type == .episode, let parent = parentIndexNumber, let index = indexNumber else { return nil }
        return DetailStrings.seasonEpisode(parent, index)
    }

    var detailRunTimeSeconds: TimeInterval? {
        runTimeTicks.map { Double($0) / 10_000_000 }
    }

    var detailDurationText: String? {
        detailRunTimeSeconds.map { $0.detailDurationText }
    }

    var detailIsPlayed: Bool {
        userData?.isPlayed ?? false
    }

    var detailPlaybackPositionTicks: Int {
        userData?.playbackPositionTicks ?? 0
    }

    var detailHasProgress: Bool {
        detailPlaybackPositionTicks > 0 && !detailIsPlayed
    }

    var detailProgress: Double? {
        guard !detailIsPlayed,
              detailPlaybackPositionTicks > 0,
              let runtime = runTimeTicks, runtime > 0 else { return nil }
        return min(1, max(0, Double(detailPlaybackPositionTicks) / Double(runtime)))
    }

    var detailShortRemainingTimeText: String? {
        RemainingTimeFormatter.shortText(duration: detailRunTimeSeconds, viewOffset: detailPlaybackPositionTicks > 0 ? Double(detailPlaybackPositionTicks) / 10_000_000 : nil)
    }

    var detailRemainingTimeText: String? {
        RemainingTimeFormatter.text(duration: detailRunTimeSeconds, viewOffset: detailPlaybackPositionTicks > 0 ? Double(detailPlaybackPositionTicks) / 10_000_000 : nil)
    }

    var detailSeasonProgress: EpisodeProgress? {
        guard type == .season else { return nil }
        if let childCount, childCount > 0, let unplayed = userData?.unplayedItemCount {
            return EpisodeProgress(watched: max(0, childCount - unplayed), total: childCount)
        }
        return nil
    }

    var detailStartedSeasonProgress: EpisodeProgress? {
        guard let progress = detailSeasonProgress, progress.watched > 0 else { return nil }
        return progress
    }

    /// Hero secondary title for card menus and episode rows.
    var detailEpisodeEyebrow: String {
        let number = indexNumber.map(DetailStrings.episodeNumber) ?? DetailStrings.episode
        guard let runtime = detailDurationText, !runtime.isEmpty else { return number }
        return "\(number) · \(runtime)"
    }

    var detailImageTag: String? {
        imageTags?["Primary"]
    }

    var detailBackdropTag: String? {
        backdropImageTags?.first
    }

    var detailCanFavorite: Bool {
        [.movie, .series, .season, .episode].contains(type)
    }

    /// Jellyfin files extras as `Video` or `Trailer`; both act as clips here.
    var detailIsClip: Bool {
        guard let raw = type?.rawValue.lowercased() else { return false }
        return raw == "video" || raw == "trailer"
    }
}

struct EpisodeProgress: Equatable {
    let watched: Int
    let total: Int

    var fraction: Double {
        total > 0 ? Double(watched) / Double(total) : 0
    }

    var isComplete: Bool {
        total > 0 && watched >= total
    }
}

// MARK: - Artwork URLs

enum DetailArtwork {
    static func imageURL(
        itemID: String,
        type: ImageType,
        tag: String?,
        client: JellyfinClient?,
        width: Int,
        height: Int? = nil
    ) -> URL? {
        guard let client else { return nil }
        let request = Paths.getItemImage(
            itemID: itemID,
            imageType: type.rawValue,
            parameters: .init(fillWidth: width, fillHeight: height, tag: tag)
        )
        return client.url(with: request, queryAPIKey: true)
    }

    /// Hero background: the series backdrop for episodes and seasons, else the
    /// item's own backdrop, then its primary image.
    static func backdropURL(for item: BaseItemDto, client: JellyfinClient?, width: Int = 3840, height: Int = 2160) -> URL? {
        if item.type == .episode || item.type == .season {
            if let id = item.parentBackdropItemID, let tag = item.parentBackdropImageTags?.first,
               let url = imageURL(itemID: id, type: .backdrop, tag: tag, client: client, width: width, height: height) {
                return url
            }
        }
        if let id = item.id, let tag = item.detailBackdropTag,
           let url = imageURL(itemID: id, type: .backdrop, tag: tag, client: client, width: width, height: height) {
            return url
        }
        if let id = item.id, let tag = item.detailImageTag,
           let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        if item.type == .episode || item.type == .season,
           let seriesID = item.seriesID, let tag = item.seriesPrimaryImageTag,
           let url = imageURL(itemID: seriesID, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        return nil
    }

    /// Portrait card poster: series poster for episodes and seasons, else own poster.
    static func portraitURL(for item: BaseItemDto, client: JellyfinClient?, width: Int = 480, height: Int = 720) -> URL? {
        if item.type == .episode || item.type == .season {
            if let seriesID = item.seriesID, let tag = item.seriesPrimaryImageTag,
               let url = imageURL(itemID: seriesID, type: .primary, tag: tag, client: client, width: width, height: height) {
                return url
            }
            if let id = item.parentPrimaryImageItemID, let tag = item.parentPrimaryImageTag,
               let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
                return url
            }
        }
        guard let id = item.id, let tag = item.detailImageTag else { return nil }
        return imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height)
    }

    /// Landscape card artwork: episode still, trailer thumbnail, else the backdrop.
    static func landscapeURL(for item: BaseItemDto, client: JellyfinClient?, width: Int = 640, height: Int = 360) -> URL? {
        if item.type == .episode || item.detailIsClip {
            if let id = item.id, let tag = item.detailImageTag,
               let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
                return url
            }
            if let url = backdropURL(for: item, client: client, width: width, height: height) {
                return url
            }
        }
        if let url = backdropURL(for: item, client: client, width: width, height: height) {
            return url
        }
        guard let id = item.id, let tag = item.detailImageTag else { return nil }
        return imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height)
    }

    /// Episode row still: own primary, season poster, then the series backdrop or poster.
    static func episodeURL(for item: BaseItemDto, client: JellyfinClient?, width: Int = 920, height: Int = 518) -> URL? {
        if let id = item.id, let tag = item.detailImageTag,
           let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        if let id = item.parentPrimaryImageItemID, let tag = item.parentPrimaryImageTag,
           let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        if let seriesID = item.seriesID, let tag = item.seriesPrimaryImageTag,
           let url = imageURL(itemID: seriesID, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        return nil
    }

    static func logoURL(for item: BaseItemDto, client: JellyfinClient?, fallback: URL? = nil) -> URL? {
        if let id = item.id, let tag = item.imageTags?["Logo"],
           let url = imageURL(itemID: id, type: .logo, tag: tag, client: client, width: 960, height: 240) {
            return url
        }
        if item.type == .episode || item.type == .season,
           let id = item.parentLogoItemID, let tag = item.parentLogoImageTag,
           let url = imageURL(itemID: id, type: .logo, tag: tag, client: client, width: 960, height: 240) {
            return url
        }
        return fallback
    }

    static func castURL(person: BaseItemPerson, client: JellyfinClient?, width: Int = 352, height: Int = 352) -> URL? {
        guard let id = person.id, let tag = person.primaryImageTag else { return nil }
        return imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height)
    }
}

// MARK: - Versions

extension MediaSourceInfo {
    var detailVideoStream: MediaStream? {
        mediaStreams?.first { $0.type == .video }
    }

    var detailAudioStream: MediaStream? {
        audioStreams.first
    }

    var audioStreams: [MediaStream] {
        (mediaStreams ?? []).filter { $0.type == .audio }
    }

    var subtitleStreams: [MediaStream] {
        (mediaStreams ?? []).filter { $0.type == .subtitle }
    }

    var detailResolutionLabel: String? {
        guard let height = detailVideoStream?.height else { return nil }
        switch height {
        case 4320: return "8K"
        case 2160: return "4K"
        default: return "\(height)p"
        }
    }

    var detailShortDynamicRangeLabel: String? {
        switch detailVideoStream?.videoRangeType {
        case .dovi, .doviWithEL, .doviWithHDR10, .doviWithHLG, .doviWithSDR, .doviWithHDR10Plus, .doviWithELHDR10Plus, .doviInvalid:
            return "DV"
        case .hdr10, .hdr10Plus:
            return "HDR"
        case .hlg:
            return "HLG"
        default:
            return nil
        }
    }

    var detailDynamicRangeLabel: String? {
        switch detailVideoStream?.videoRangeType {
        case .dovi, .doviWithEL, .doviWithHDR10, .doviWithHLG, .doviWithSDR, .doviWithHDR10Plus, .doviWithELHDR10Plus, .doviInvalid:
            return "Dolby Vision"
        case .hdr10Plus:
            return "HDR10+"
        case .hdr10:
            return "HDR10"
        case .hlg:
            return "HLG"
        case .sdr:
            return "SDR"
        default:
            return nil
        }
    }

    var detailAudioChannelsLabel: String? {
        guard let channels = detailAudioStream?.channels, channels >= 6 else { return nil }
        return Self.channelLabel(channels)
    }

    var detailVideoCodecLabel: String? {
        switch detailVideoStream?.codec?.lowercased() {
        case nil, "": return nil
        case "h264": return "H.264"
        case "hevc": return "HEVC"
        case let codec?: return codec.uppercased()
        }
    }

    var detailAudioLabel: String? {
        let audio = detailAudioStream
        let codec: String? = switch audio?.codec?.lowercased() {
        case nil, "": nil
        case "truehd": "TrueHD"
        case "eac3": "E-AC-3"
        case "ac3": "AC-3"
        case "dca", "dts": "DTS"
        case "flac": "FLAC"
        case "aac": "AAC"
        case "opus": "Opus"
        case let value?: value.uppercased()
        }
        let channels = audio?.channels.map(Self.channelLabel)
        let components = [codec, channels].compactMap { $0 }
        return components.isEmpty ? nil : components.joined(separator: " ")
    }

    var detailBadgeLabels: [String] {
        [detailResolutionLabel, detailShortDynamicRangeLabel, detailAudioChannelsLabel].compactMap { $0 }
    }

    var detailShortLabel: String {
        let components = [detailResolutionLabel, detailShortDynamicRangeLabel].compactMap { $0 }
        if components.isEmpty {
            return detailTechnicalLabel
        }
        return components.joined(separator: " ")
    }

    var detailTechnicalLabel: String {
        let components = [detailResolutionLabel, detailDynamicRangeLabel, detailVideoCodecLabel].compactMap { $0 }
        if components.isEmpty {
            return container?.uppercased() ?? DetailStrings.version
        }
        return components.joined(separator: " · ")
    }

    var detailVersionDetailLabel: String {
        let sizeText: String? = if let size {
            ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        } else {
            nil
        }
        let bitrateText: String? = if let bitrate {
            String(format: "%.1f Mbps", Double(bitrate) / 1_000_000)
        } else {
            nil
        }
        return [detailAudioLabel, sizeText, bitrateText, path.map { URL(fileURLWithPath: $0).lastPathComponent }]
            .compactMap { $0?.isEmpty == false ? $0 : nil }
            .joined(separator: " · ")
    }

    var detailIsAvailable: Bool {
        id != nil
    }

    private static func channelLabel(_ channels: Int) -> String {
        switch channels {
        case 1: "1.0"
        case 2: "2.0"
        case 6: "5.1"
        case 8: "7.1"
        default: "\(channels)ch"
        }
    }
}

enum DetailVersionLabels {
    /// Row titles, matching Strimr: a shared technical label, unless the server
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
}

// MARK: - Tracks

struct DetailTrack: Identifiable, Hashable {
    let id: Int
    let displayTitle: String
    let secondaryTitle: String?
    let isDefault: Bool

    init?(stream: MediaStream) {
        guard let index = stream.index else { return nil }
        id = index
        let trimmedTitle = stream.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle?.isEmpty == false ? trimmedTitle : nil
        let display = stream.displayTitle ?? title ?? stream.language ?? stream.codec ?? ""
        displayTitle = display.isEmpty ? "Track \(index)" : display
        if let title, display.range(of: title, options: .caseInsensitive) == nil {
            secondaryTitle = title
        } else {
            secondaryTitle = nil
        }
        isDefault = stream.isDefault ?? false
    }
}
