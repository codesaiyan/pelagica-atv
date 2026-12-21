//
//  LiveTVView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct LiveTVView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator

    @StateObject private var model = LiveTVModel()
    @AppStorage(LiveTVSection.defaultsKey) private var section: LiveTVSection = .onNow
    @State private var selectedProgram: ProgramSelection?

    var body: some View {
        ZStack {
            PelagicaBackground()

            Group {
                if model.didFailToLoadChannels {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        LiveTVMessage(
                            title: i18n.t("live:channels_error_title"),
                            description: i18n.t("live:channels_error_description"),
                            systemImage: "exclamationmark.triangle"
                        )
                    }
                } else if !model.isLoadingChannels && model.allChannels.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        LiveTVMessage(
                            title: i18n.t("live:no_channels_title"),
                            description: i18n.t("live:no_channels_description"),
                            systemImage: "tv"
                        )
                    }
                } else {
                    switch section {
                    case .onNow:
                        LiveTVOnNowView(model: model, header: header, onPlay: play, onSelectProgram: select)
                    case .channels:
                        LiveTVChannelsView(model: model, header: header, onPlay: play, onSelectProgram: select)
                    }
                }
            }
        }
        .fullScreenCover(item: $selectedProgram) { selection in
            ProgramDetailView(selection: selection, now: model.now) { channelID in
                selectedProgram = nil
                Task {
                    // Presenting the player while this cover is still dismissing drops the player
                    try? await Task.sleep(for: .milliseconds(600))
                    let channel = model.allChannels.first { $0.id == channelID } ?? BaseItemDto(id: channelID, type: .tvChannel)
                    play(channel)
                }
            }
        }
        .task {
            model.configure(client: appState.client, userID: appState.currentUser?.id)
            await model.loadChannels()
            async let rows: Void = model.loadRows()
            async let guide: Void = model.loadGuide()
            _ = await (rows, guide)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                model.tick()
            }
        }
        .onChange(of: model.guideStart) {
            Task { await model.loadGuide() }
        }
        .onChange(of: navigationCoordinator.playbackTarget == nil) { _, isClosed in
            guard isClosed else { return }
            Task {
                await model.loadChannels()
                await model.loadRows()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 20) {
            Text(i18n.t("live:title"))
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(.white)
                .padding(.trailing, 20)

            ForEach(LiveTVSection.allCases) { option in
                Button {
                    section = option
                } label: {
                    Label(option.title, systemImage: option.systemImage)
                }
                .buttonStyle(LiveTVSegmentButtonStyle(isSelected: section == option))
            }

            Spacer(minLength: 20)

            if section != .onNow {
                PelagicaPicker(
                    title: i18n.t("live:tab_channels"),
                    selection: $model.category,
                    options: LiveTVCategory.allCases.map { PelagicaPickerOption(value: $0, label: $0.title) }
                )
                .frame(width: 340)

                Button {
                    model.sortMode = model.sortMode == .number ? .name : .number
                } label: {
                    Label(model.sortMode.title, systemImage: model.sortMode == .number ? "number" : "textformat")
                }
                .buttonStyle(LiveTVSegmentButtonStyle(isSelected: false))
            }
        }
        .padding(.horizontal, 60)
        .padding(.top, 20)
        .padding(.bottom, 10)
        .focusSection()
    }

    // MARK: Actions

    private func play(_ channel: BaseItemDto) {
        guard channel.id != nil else { return }
        navigationCoordinator.playbackTarget = PlaybackTarget(item: channel, startTicks: 0)
    }

    private func select(_ program: BaseItemDto, channel: BaseItemDto?) {
        selectedProgram = ProgramSelection(program: program, channel: channel)
    }
}

// MARK: - On Now

private struct LiveTVOnNowView<Header: View>: View {
    @ObservedObject var model: LiveTVModel
    let header: Header
    let onPlay: (BaseItemDto) -> Void
    let onSelectProgram: (BaseItemDto, BaseItemDto?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header

                let recent = model.recentChannels
                if !recent.isEmpty {
                    HomeSectionRow(title: i18n.t("live:row_recent_channels")) {
                        ForEach(recent, id: \.id) { channel in
                            RecentChannelCard(channel: channel, now: model.now) { onPlay(channel) }
                        }
                    }
                }

                ForEach(LiveTVModel.programRows) { row in
                    let programs = model.programs(for: row)
                    if model.isLoadingRows {
                        HomeSectionRow(title: row.title) {
                            ForEach(0..<5, id: \.self) { _ in
                                SkeletonView()
                                    .frame(width: 420, height: 236)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    } else if !programs.isEmpty {
                        HomeSectionRow(title: row.title) {
                            ForEach(programs, id: \.id) { program in
                                ProgramCard(program: program, now: model.now) {
                                    onSelectProgram(program, model.allChannels.first { $0.id == program.channelID })
                                }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
    }
}

// MARK: - Channels

private struct LiveTVChannelsView<Header: View>: View {
    @ObservedObject var model: LiveTVModel
    let header: Header
    let onPlay: (BaseItemDto) -> Void
    let onSelectProgram: (BaseItemDto, BaseItemDto?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                let channels = model.visibleChannels
                if model.isLoadingVisibleChannels {
                    VStack(spacing: 14) {
                        ForEach(0..<6, id: \.self) { _ in
                            SkeletonView()
                                .frame(height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                        }
                    }
                    .padding(.horizontal, 60)
                } else if channels.isEmpty {
                    LiveTVMessage(
                        title: i18n.t("live:no_results_title"),
                        description: i18n.t("live:no_results_description"),
                        systemImage: "magnifyingglass"
                    )
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(channels, id: \.id) { channel in
                            row(for: channel)
                        }
                    }
                    .padding(.horizontal, 60)
                    .focusSection()
                }
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
    }

    private func row(for channel: BaseItemDto) -> some View {
        let (current, next) = model.currentAndNext(for: channel)
        let isFavorite = model.isFavorite(channel)
        return Button {
            onPlay(channel)
        } label: {
            HStack(spacing: 24) {
                Text(channel.channelDisplayNumber ?? "")
                    .font(.system(size: 24, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 80, alignment: .trailing)

                ChannelLogoView(channel: channel, width: 110, height: 62)

                Text(channel.name ?? "")
                    .font(.system(size: 26, weight: .semibold))
                    .lineLimit(2)
                    .frame(width: 280, alignment: .leading)

                VStack(alignment: .leading, spacing: 8) {
                    if let current {
                        Text(current.name ?? "")
                            .font(.system(size: 24, weight: .medium))
                            .lineLimit(1)
                        HStack(spacing: 16) {
                            Text(current.programTimeRange ?? "")
                                .font(.system(size: 20).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.6))
                            if let progress = current.airingProgress(at: model.now) {
                                LiveProgressBar(value: progress, height: 5)
                                    .frame(width: 220)
                            }
                        }
                    } else {
                        Text(i18n.t("live:guide_no_data"))
                            .font(.system(size: 22))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 8) {
                    if let next, let startDate = next.startDate {
                        Text("\(i18n.t("live:up_next")) · \(LiveTVFormat.time(startDate))".uppercased())
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                        Text(next.name ?? "")
                            .font(.system(size: 22))
                            .lineLimit(1)
                    }
                }
                .frame(width: 380, alignment: .leading)

                Image(systemName: "heart.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.red)
                    .opacity(isFavorite ? 1 : 0)
            }
            .padding(.horizontal, 24)
            .frame(height: 110)
        }
        .buttonStyle(LiveTVRowButtonStyle())
        .contextMenu {
            Button {
                model.toggleFavorite(channel)
            } label: {
                Label(
                    isFavorite ? i18n.t("live:unfavorite_channel") : i18n.t("live:favorite_channel"),
                    systemImage: isFavorite ? "heart.slash" : "heart"
                )
            }
            if let current {
                Button {
                    onSelectProgram(current, channel)
                } label: {
                    Label(current.name ?? "", systemImage: "info.circle")
                }
            }
            if let next {
                Button {
                    onSelectProgram(next, channel)
                } label: {
                    Label("\(i18n.t("live:up_next")): \(next.name ?? "")", systemImage: "clock")
                }
            }
        }
    }
}
