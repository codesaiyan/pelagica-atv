//
//  DetailArtwork.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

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
    static func backdropURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        width: Int = 3840,
        height: Int = 2160
    ) -> URL? {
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
           let url = imageURL(
               itemID: seriesID,
               type: .primary,
               tag: tag,
               client: client,
               width: width,
               height: height
           ) {
            return url
        }
        return nil
    }

    /// Portrait card poster: series poster for episodes and seasons, else own poster.
    static func portraitURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        width: Int = 480,
        height: Int = 720
    ) -> URL? {
        if item.type == .episode || item.type == .season {
            if let seriesID = item.seriesID, let tag = item.seriesPrimaryImageTag,
               let url = imageURL(
                   itemID: seriesID,
                   type: .primary,
                   tag: tag,
                   client: client,
                   width: width,
                   height: height
               ) {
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
    static func landscapeURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        width: Int = 640,
        height: Int = 360
    ) -> URL? {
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
    static func episodeURL(
        for item: BaseItemDto,
        client: JellyfinClient?,
        width: Int = 920,
        height: Int = 518
    ) -> URL? {
        if let id = item.id, let tag = item.detailImageTag,
           let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        if let id = item.parentPrimaryImageItemID, let tag = item.parentPrimaryImageTag,
           let url = imageURL(itemID: id, type: .primary, tag: tag, client: client, width: width, height: height) {
            return url
        }
        if let seriesID = item.seriesID, let tag = item.seriesPrimaryImageTag,
           let url = imageURL(
               itemID: seriesID,
               type: .primary,
               tag: tag,
               client: client,
               width: width,
               height: height
           ) {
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
        case .dovi, .doviWithEL, .doviWithHDR10, .doviWithHLG, .doviWithSDR,
             .doviWithHDR10Plus, .doviWithELHDR10Plus, .doviInvalid:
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
        case .dovi, .doviWithEL, .doviWithHDR10, .doviWithHLG, .doviWithSDR,
             .doviWithHDR10Plus, .doviWithELHDR10Plus, .doviInvalid:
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
            Int64(size).formatted(.byteCount(style: .file))
        } else {
            nil
        }
        let bitrateText: String? = bitrate.map {
            "\((Double($0) / 1_000_000).formatted(.number.precision(.fractionLength(1)))) Mbps"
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

// MARK: - Tracks
