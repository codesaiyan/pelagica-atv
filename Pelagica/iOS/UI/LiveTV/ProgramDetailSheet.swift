//
//  ProgramDetailSheet.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ProgramDetailSheet: View {
    @EnvironmentObject private var appState: AppState

    let selection: ProgramSelection
    let now: Date
    let onWatch: (String) -> Void

    @State private var isOverviewExpanded = false

    private var program: BaseItemDto { selection.program }
    private var channelID: String? { program.channelID ?? selection.channel?.id }
    private var progress: Double? { program.airingProgress(at: now) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                artwork
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay(alignment: .bottom) {
                        if let progress {
                            LiveProgressBar(value: progress, height: 4)
                        }
                    }

                VStack(alignment: .leading, spacing: 12) {
                    if progress != nil {
                        LiveBadge()
                    }

                    Text(program.name ?? i18n.t("no_title"))
                        .font(.title2.weight(.bold))

                    if let episodeInfo = program.programEpisodeInfo {
                        Text(episodeInfo)
                            .font(.subheadline)
                    }

                    Text(schedule)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)

                    channelRow

                    if let genres = program.genres, !genres.isEmpty {
                        Text(genres.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let overview = program.overview, !overview.isEmpty {
                        Text(overview)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(isOverviewExpanded ? nil : 3)
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation { isOverviewExpanded.toggle() } }
                    }

                    if let channelID {
                        Button {
                            onWatch(channelID)
                        } label: {
                            Label(
                                progress != nil ? i18n.t("live:watch_now") : i18n.t("live:guide_watch_channel"),
                                systemImage: "play.fill"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(.black)
                        .controlSize(.large)
                        .padding(.top, 4)
                    }
                }
                .padding()
            }
        }
    }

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
            HStack(spacing: 10) {
                if let channel = selection.channel {
                    ChannelLogo(channel: channel)
                    if let number = channel.channelDisplayNumber {
                        Text(number)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Text(name ?? "")
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    @ViewBuilder
    private var artwork: some View {
        let image = ItemImages.program(program)
        RemoteImage(
            url: ItemImages.url(image?.source, client: appState.client, width: 1000),
            contentMode: image?.isChannelLogo == true ? .fit : .fill,
            fallbackSymbol: "tv"
        )
        .padding(image?.isChannelLogo == true ? 48 : 0)
        .background(Color.white.opacity(0.06))
    }
}
