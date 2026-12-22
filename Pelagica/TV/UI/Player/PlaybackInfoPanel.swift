//
//  PlaybackInfoPanel.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Right-anchored playback info panel in the Sodalite stats panel style.
struct PlaybackInfoPanel: View {
    let controller: PlayerEngineController
    let details: PlaybackInfoDetails
    private let clock: any Clock<Duration>

    @State private var staticSections: [Section] = []
    @State private var engineSection: Section?
    @State private var lastEngineSnapshot: EngineSnapshot?

    static let refreshInterval: Duration = .seconds(1)
    private static let panelWidth: CGFloat = 560
    private static let panelCornerRadius: CGFloat = 18

    init(
        controller: PlayerEngineController,
        details: PlaybackInfoDetails,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.controller = controller
        self.details = details
        self.clock = clock
    }

    struct Row: Identifiable, Equatable {
        let label: String
        let value: String
        var id: String { label }
    }

    struct Section: Identifiable, Equatable {
        let title: String
        let rows: [Row]
        var id: String { title }
    }

    /// The values that can change during playback. Compared before rebuilding engine rows, so a
    /// paused video does not assign new state every second.
    private struct EngineSnapshot: Equatable {
        let state: String
        let phase: String
        let route: String
        let format: String
        let bufferedSecond: Int?
        let audioDecoder: String?
        let streamURL: URL?
        let upscale: String?
        let positionSecond: Int
        let durationSecond: Int
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutSpacing.panelSectionGap) {
                Text(Strings.Player.statsTitle)
                    .font(.playerStatsTitle)
                    .foregroundStyle(.white)
                ForEach(staticSections) { section in
                    SectionView(section: section)
                }
                if let engineSection {
                    SectionView(section: engineSection)
                }
            }
            .padding(LayoutSpacing.panelInset)
            .frame(width: Self.panelWidth, alignment: .topLeading)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
        )
        .environment(\.colorScheme, .dark)
        .overlay(
            RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 18, y: 6)
        .task(id: detailsKey) {
            staticSections = makeStaticSections()
        }
        .task {
            await Self.runRefreshLoop(clock: clock, interval: Self.refreshInterval) {
                refreshEngineSection()
            }
        }
    }

    private struct SectionView: View {
        let section: Section

        var body: some View {
            VStack(alignment: .leading, spacing: LayoutSpacing.compact) {
                Text(section.title.uppercased())
                    .font(.playerStatsSection)
                    .foregroundStyle(.tint)
                    .padding(.bottom, LayoutSpacing.hairline)
                ForEach(section.rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: LayoutSpacing.medium) {
                        Text(row.label)
                            .font(.playerStatsRow)
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 180, alignment: .leading)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(row.value)
                            .font(.playerStatsRow)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

private extension PlaybackInfoPanel {
    /// Rebuilds server rows only when the details for this playback change.
    var detailsKey: String {
        [
            details.playMethod.rawValue,
            details.mediaSource.id ?? "",
            details.playSessionID ?? "",
            details.audioStream?.index.map(String.init) ?? "",
            details.subtitleStream?.index.map(String.init) ?? "",
            details.isSubtitleBurnedIn ? "1" : "0",
            controller.loadedURL?.absoluteString ?? ""
        ].joined(separator: "|")
    }

    func makeStaticSections() -> [Section] {
        var sections = [playbackSection, sourceSection]
        if let video = details.videoStream { sections.append(videoSection(video)) }
        if let audio = details.audioStream { sections.append(audioSection(audio)) }
        sections.append(subtitleSection)
        return sections
    }

    var playbackSection: Section {
        var rows = [
            Row(label: "Method", value: details.playMethod.rawValue),
            Row(label: "Session", value: details.playSessionID ?? "–"),
            Row(label: "Stream", value: redactedStreamPath(controller.loadedURL) ?? "–")
        ]
        let reasons = details.transcodeReasons
        if !reasons.isEmpty {
            rows.append(Row(label: "Reasons", value: reasons.joined(separator: ", ")))
        }
        if let container = details.mediaSource.transcodingContainer, details.playMethod == .transcode {
            let subProtocol = details.mediaSource.transcodingSubProtocol?.rawValue
            rows.append(Row(
                label: "Output",
                value: [container, subProtocol].compactMap { $0 }.joined(separator: " / ")
            ))
        }
        return Section(title: "Playback", rows: rows)
    }

    var sourceSection: Section {
        let source = details.mediaSource
        return Section(title: "Source", rows: [
            Row(label: "File", value: source.path.map { ($0 as NSString).lastPathComponent } ?? source.name ?? "–"),
            Row(label: "Container", value: source.container ?? "–"),
            Row(
                label: "Size",
                value: source.size.map {
                    Int64($0).formatted(.byteCount(style: .file))
                } ?? "–"
            ),
            Row(label: "Bitrate", value: Self.bitrate(source.bitrate))
        ])
    }

    func videoSection(_ video: MediaStream) -> Section {
        let resolution = both(video.width, video.height).map { "\($0)×\($1)" } ?? "–"
        let aspect = [video.aspectRatio, video.isAnamorphic == true ? "anamorphic" : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
        let color = [video.colorPrimaries, video.colorTransfer].compactMap { $0 }.joined(separator: " / ")
        return Section(title: "Video", rows: [
            Row(
                label: "Codec",
                value: Self.join(
                    video.codec?.uppercased(),
                    video.profile,
                    video.level.map { "L\(Self.number($0))" }
                )
            ),
            Row(label: "Resolution", value: resolution),
            Row(
                label: "Frame rate",
                value: video.realFrameRate.map {
                    "\(Self.number(Double($0))) fps" + (video.isInterlaced == true ? " (interlaced)" : "")
                } ?? "–"
            ),
            Row(label: "Bitrate", value: Self.bitrate(video.bitRate)),
            Row(
                label: "Range",
                value: Self.join(
                    video.videoRangeType?.rawValue,
                    video.bitDepth.map { "\($0)-bit" },
                    video.pixelFormat
                )
            ),
            Row(label: "Color", value: color.isEmpty ? "–" : color),
            Row(label: "Aspect", value: aspect.isEmpty ? "–" : aspect)
        ])
    }

    func audioSection(_ audio: MediaStream) -> Section {
        Section(title: "Audio", rows: [
            Row(label: "Track", value: audio.displayTitle ?? audio.language ?? "–"),
            Row(label: "Codec", value: Self.join(audio.codec?.uppercased(), audio.profile)),
            Row(label: "Channels", value: Self.join(audio.channels.map(String.init), audio.channelLayout)),
            Row(label: "Sample rate", value: audio.sampleRate.map { "\(Self.number(Double($0) / 1000)) kHz" } ?? "–"),
            Row(label: "Bitrate", value: Self.bitrate(audio.bitRate))
        ])
    }

    var subtitleSection: Section {
        guard let subtitle = details.subtitleStream else {
            return Section(title: "Subtitles", rows: [Row(label: "Track", value: "Off")])
        }
        let delivery = details.isSubtitleBurnedIn
            ? "burned in"
            : subtitle.isExternal == true ? "external" : "embedded"
        return Section(title: "Subtitles", rows: [
            Row(label: "Track", value: subtitle.displayTitle ?? subtitle.language ?? "–"),
            Row(
                label: "Format",
                value: Self.join(
                    subtitle.codec?.uppercased(),
                    delivery,
                    subtitle.isForced == true ? "forced" : nil
                )
            )
        ])
    }

    func refreshEngineSection() {
        let current = controller.diagnostics()
        let currentSeconds = controller.currentSeconds
        let durationSeconds = controller.durationSeconds
        let bufferedSeconds = current.bufferedSeconds - currentSeconds
        let upscaleText = controller.upscaleStatus.map(UpscaleStatusLabel.text(for:))
        let snapshot = EngineSnapshot(
            state: current.state,
            phase: current.phase,
            route: current.route,
            format: current.format,
            bufferedSecond: bufferedSeconds > 0 ? Int(bufferedSeconds) : nil,
            audioDecoder: current.audioDecoder,
            streamURL: current.streamURL,
            upscale: upscaleText,
            positionSecond: Int(currentSeconds),
            durationSecond: Int(durationSeconds)
        )
        guard snapshot != lastEngineSnapshot else { return }
        lastEngineSnapshot = snapshot
        var rows = [
            Row(label: "State", value: current.state),
            Row(label: "Phase", value: current.phase),
            Row(label: "Route", value: current.route),
            Row(label: "Range", value: current.format),
            Row(
                label: "Position",
                value: "\(ScrubberBar.format(currentSeconds)) / " +
                    "\(ScrubberBar.format(durationSeconds))"
            ),
            Row(label: "Buffered", value: bufferedSeconds > 0 ? "+\(ScrubberBar.format(bufferedSeconds))" : "–"),
            Row(label: "Audio path", value: current.audioDecoder ?? "–")
        ]
        if let upscaleText {
            rows.append(Row(label: "Upscaling", value: upscaleText))
        }
        engineSection = Section(title: "Engine", rows: rows)
    }

    /// The stream URL without its API key, so the panel is safe to screenshot
    func redactedStreamPath(_ url: URL?) -> String? {
        guard let url,
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        components.queryItems = components.queryItems?.filter { !["api_key", "apikey"].contains($0.name.lowercased()) }
        components.scheme = nil
        components.host = nil
        components.port = nil
        return components.string
    }

    static func bitrate(_ bitsPerSecond: Int?) -> String {
        guard let bitsPerSecond, bitsPerSecond > 0 else { return "–" }
        if bitsPerSecond >= 1_000_000 {
            return "\(number(Double(bitsPerSecond) / 1_000_000)) Mbps"
        }
        return "\(bitsPerSecond / 1000) kbps"
    }

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    static func join(_ parts: String?...) -> String {
        let joined = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return joined.isEmpty ? "–" : joined
    }
}

private func both<A, B>(_ first: A?, _ second: B?) -> (A, B)? {
    guard let first, let second else { return nil }
    return (first, second)
}

extension PlaybackInfoPanel {
    /// Refreshes once at start, then waits one interval on the injected clock.
    @MainActor
    static func runRefreshLoop(
        clock: any Clock<Duration>,
        interval: Duration,
        refresh: @MainActor () -> Void
    ) async {
        while !Task.isCancelled {
            refresh()
            try? await clock.sleep(for: interval)
        }
    }
}
