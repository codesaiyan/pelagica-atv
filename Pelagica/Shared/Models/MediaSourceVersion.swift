//
//  MediaSourceVersion.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

extension MediaSourceInfo {
    var primaryVideoStream: MediaStream? {
        mediaStreams?.first { $0.type == .video }
    }

    var primaryAudioStream: MediaStream? {
        mediaStreams?.first { $0.type == .audio }
    }

    var versionName: String {
        name ?? container ?? Strings.Player.unknown
    }

    var versionSize: String? {
        guard let size, size > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    /// "4K", "1080p" and so on. The width is compared at a 16:9 shape, so a wide film still reads right.
    var versionResolution: String? {
        guard let video = primaryVideoStream else { return nil }
        let width = video.width ?? 0
        let height = video.height ?? 0
        let shape = max(width, height * 16 / 9)
        switch shape {
        case 3840...: return "4K"
        case 2560...: return "1440p"
        case 1920...: return video.isInterlaced == true ? "1080i" : "1080p"
        case 1280...: return "720p"
        default: return height > 0 ? "\(height)\(video.isInterlaced == true ? "i" : "p")" : nil
        }
    }

    var versionCodec: String? {
        primaryVideoStream?.codec?.uppercased()
    }

    var versionBitrate: String? {
        Self.bitrateText(bitrate)
    }

    var versionAudio: String? {
        guard let audio = primaryAudioStream else { return nil }
        let parts = [audio.codec?.uppercased(), audio.channelLayout ?? audio.channels.map(String.init)]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// One line that names the version and its main specs: "Director's Cut · 4K · HEVC · 45 GB".
    var versionLabel: String {
        var parts = [versionName]
        for spec in [versionResolution, versionCodec, versionSize].compactMap({ $0 }) {
            if !parts.contains(where: { $0.caseInsensitiveCompare(spec) == .orderedSame }) {
                parts.append(spec)
            }
        }
        return parts.joined(separator: " · ")
    }

    /// The second line: "68 Mbps · TrueHD 7.1 · MKV".
    var versionDetails: String? {
        var parts = [versionBitrate, versionAudio].compactMap { $0 }
        if let container, !container.isEmpty,
           !parts.contains(where: { $0.caseInsensitiveCompare(container) == .orderedSame }) {
            parts.append(container.uppercased())
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var versionTitle: String { versionName }

    private static func bitrateText(_ bitsPerSecond: Int?) -> String? {
        guard let bitsPerSecond, bitsPerSecond > 0 else { return nil }
        let mbps = Double(bitsPerSecond) / 1_000_000
        if mbps >= 10 {
            return "\(Int(mbps.rounded())) Mbps"
        }
        return String(format: "%.1f Mbps", mbps)
    }
}
