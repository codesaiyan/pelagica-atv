//
//  ProgramDetailView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ProgramDetailView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let selection: ProgramSelection
    let now: Date
    let onWatch: (String) -> Void

    private var program: BaseItemDto { selection.program }
    private var channelID: String? { program.channelID ?? selection.channel?.id }

    var body: some View {
        ZStack {
            PelagicaBackground()

            HStack(alignment: .top, spacing: 70) {
                artwork
                    .frame(width: 800, height: 450)
                    .clipShape(RoundedRectangle(cornerRadius: 24))

                VStack(alignment: .leading, spacing: 22) {
                    if progress != nil {
                        LiveBadge()
                    }

                    Text(program.name ?? i18n.t("no_title"))
                        .font(.system(size: 52, weight: .bold))
                        .lineLimit(3)

                    if let episodeInfo = program.programEpisodeInfo {
                        Text(episodeInfo)
                            .font(.system(size: 28, weight: .medium))
                    }

                    Text(schedule)
                        .font(.system(size: 26).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))

                    channelRow

                    if let genres = program.genres, !genres.isEmpty {
                        Text(genres.joined(separator: " · "))
                            .font(.system(size: 22))
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    if let overview = program.overview, !overview.isEmpty {
                        Text(overview)
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(7)
                    }

                    if let channelID {
                        Button {
                            onWatch(channelID)
                        } label: {
                            Label(
                                progress != nil ? i18n.t("live:watch_now") : i18n.t("live:guide_watch_channel"),
                                systemImage: "play.fill"
                            )
                        }
                        .buttonStyle(PelagicaButtonStyle())
                        .frame(width: 440)
                        .padding(.top, 10)
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(80)
        }
        .onExitCommand { dismiss() }
    }

    private var progress: Double? { program.airingProgress(at: now) }

    private var schedule: String {
        var parts: [String] = []
        if let startDate = program.startDate {
            let day = LiveTVFormat.day(startDate)
            if !day.isEmpty { parts.append(day) }
        }
        if let range = program.programTimeRange { parts.append(range) }
        if progress != nil, let minutes = program.minutesLeft(at: now) {
            parts.append(i18n.t("live:minutes_left", count: minutes, ["count": minutes]))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var channelRow: some View {
        let name = selection.channel?.name ?? program.channelName
        if name != nil || selection.channel != nil {
            HStack(spacing: 16) {
                if let channel = selection.channel {
                    ChannelLogoView(channel: channel, width: 88, height: 50)
                    if let number = channel.channelDisplayNumber {
                        Text(number)
                            .font(.system(size: 24, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                Text(name ?? "")
                    .font(.system(size: 26, weight: .semibold))
            }
        }
    }

    @ViewBuilder
    private var artwork: some View {
        let image = ItemImages.program(program)
        ZStack(alignment: .bottom) {
            Color.white.opacity(0.06)
            AsyncImage(url: ItemImages.url(image?.source, client: appState.client, width: 1600)) { phase in
                if let loaded = phase.image {
                    if image?.isChannelLogo == true {
                        loaded.resizable().scaledToFit().padding(120)
                    } else {
                        loaded.resizable().scaledToFill()
                    }
                } else {
                    Image(systemName: "tv")
                        .font(.system(size: 80))
                        .foregroundStyle(.white.opacity(0.3))
                }
            }
            .frame(width: 800, height: 450)
            .clipped()
            if let progress {
                LiveProgressBar(value: progress, height: 8)
                    .padding(20)
            }
        }
    }
}
