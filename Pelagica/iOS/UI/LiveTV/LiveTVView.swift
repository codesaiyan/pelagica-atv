//
//  LiveTVView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct LiveTVView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var playerPresenter: PlayerPresenter

    @StateObject private var model = LiveTVModel()
    @AppStorage(LiveTVSection.defaultsKey) private var section: LiveTVSection = .onNow
    @State private var selectedProgram: ProgramSelection?

    var body: some View {
        NavigationStack {
            content
                .safeAreaInset(edge: .top, spacing: 0) { sectionPicker }
                .modifier(ChannelSearch(isEnabled: section != .onNow, text: $model.searchText))
                .navigationTitle(i18n.t("live:title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if section != .onNow {
                        ToolbarItem(placement: .topBarLeading) { filterMenu }
                    }
                }
                .profileToolbar()
        }
        .sheet(item: $selectedProgram) { selection in
            ProgramDetailSheet(selection: selection, now: model.now) { channelID in
                selectedProgram = nil
                Task {
                    // Presenting the player while the sheet is still dismissing breaks playback
                    try? await Task.sleep(for: .milliseconds(600))
                    play(model.allChannels.first { $0.id == channelID } ?? BaseItemDto(id: channelID, type: .tvChannel))
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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
        .onChange(of: playerPresenter.target == nil) { _, isClosed in
            guard isClosed else { return }
            Task {
                await model.loadChannels()
                await model.loadRows()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.didFailToLoadChannels {
            ContentUnavailableView(
                i18n.t("live:channels_error_title"),
                systemImage: "exclamationmark.triangle",
                description: Text(i18n.t("live:channels_error_description"))
            )
        } else if !model.isLoadingChannels && model.allChannels.isEmpty {
            ContentUnavailableView(
                i18n.t("live:no_channels_title"),
                systemImage: "tv",
                description: Text(i18n.t("live:no_channels_description"))
            )
        } else {
            switch section {
            case .onNow:
                LiveTVOnNow(model: model, onPlay: play, onSelectProgram: select)
            case .channels:
                channelSection { LiveTVChannelList(model: model, onPlay: play, onSelectProgram: select) }
            }
        }
    }

    @ViewBuilder
    private func channelSection<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if model.isLoadingVisibleChannels {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.visibleChannels.isEmpty {
            ContentUnavailableView(
                i18n.t("live:no_results_title"),
                systemImage: "magnifyingglass",
                description: Text(i18n.t("live:no_results_description"))
            )
        } else {
            content()
        }
    }

    private var sectionPicker: some View {
        Picker(i18n.t("live:title"), selection: $section) {
            ForEach(LiveTVSection.allCases) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var filterMenu: some View {
        Menu {
            Picker(i18n.t("live:tab_channels"), selection: $model.category) {
                ForEach(LiveTVCategory.allCases) { category in
                    Label(category.title, systemImage: category.systemImage).tag(category)
                }
            }
            Picker(selection: $model.sortMode) {
                ForEach(LiveTVSortMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            } label: {
                Text(model.sortMode.title)
            }
        } label: {
            Image(systemName: model.category == .all
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
    }

    private func play(_ channel: BaseItemDto) {
        guard channel.id != nil else { return }
        playerPresenter.target = PlaybackTarget(item: channel, startTicks: 0)
    }

    private func select(_ program: BaseItemDto, channel: BaseItemDto?) {
        selectedProgram = ProgramSelection(program: program, channel: channel)
    }
}

private struct ChannelSearch: ViewModifier {
    let isEnabled: Bool
    @Binding var text: String

    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: i18n.t("live:search_placeholder"))
        } else {
            content
        }
    }
}

// MARK: - Shared bits

struct ChannelLogo: View {
    @EnvironmentObject private var appState: AppState
    let channel: BaseItemDto
    var width: CGFloat = 56
    var height: CGFloat = 32

    var body: some View {
        AsyncImage(url: ItemImages.url(ItemImages.channelLogo(channel), client: appState.client, width: Int(width * 3))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "tv")
                    .font(.system(size: height * 0.5))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: width, height: height)
    }
}

struct LiveProgressBar: View {
    let value: Double
    var height: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(.white)
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
    }
}

struct LiveBadge: View {
    var body: some View {
        Text(i18n.t("live:badge_live").uppercased())
            .font(.caption2.weight(.heavy))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(.white)
    }
}

// MARK: - On Now

private struct LiveTVOnNow: View {
    @ObservedObject var model: LiveTVModel
    let onPlay: (BaseItemDto) -> Void
    let onSelectProgram: (BaseItemDto, BaseItemDto?) -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                let recent = model.recentChannels
                if !recent.isEmpty {
                    Shelf(title: i18n.t("live:row_recent_channels")) {
                        ForEach(recent, id: \.id) { channel in
                            recentCard(channel)
                        }
                    }
                }

                ForEach(LiveTVModel.programRows) { row in
                    let programs = model.programs(for: row)
                    if model.isLoadingRows {
                        PlaceholderShelf(title: row.title, isLandscape: true)
                    } else if !programs.isEmpty {
                        Shelf(title: row.title) {
                            ForEach(programs, id: \.id) { program in
                                LiveProgramCard(program: program, now: model.now) {
                                    onSelectProgram(program, model.allChannels.first { $0.id == program.channelID })
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical)
        }
        .refreshable { await model.loadRows() }
    }

    private func recentCard(_ channel: BaseItemDto) -> some View {
        let progress = channel.currentProgram?.airingProgress(at: model.now)
        return Button {
            onPlay(channel)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ChannelLogo(channel: channel, width: 48, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(channel.name ?? "")
                            .font(.subheadline.weight(.semibold))
                        if let number = channel.channelDisplayNumber {
                            Text(number)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                }
                Text(channel.currentProgram?.name ?? " ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                LiveProgressBar(value: progress ?? 0)
                    .opacity(progress == nil ? 0 : 1)
            }
            .padding(12)
            .frame(width: 210 * CardMetrics.landscapeScale(sizeClass), alignment: .leading)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct LiveProgramCard: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.horizontalSizeClass) private var sizeClass
    let program: BaseItemDto
    let now: Date
    let action: () -> Void

    private var width: CGFloat { 260 * CardMetrics.landscapeScale(sizeClass) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                artwork
                    .frame(width: width, height: width * 9 / 16)
                    .overlay(alignment: .bottom) {
                        if let progress = program.airingProgress(at: now) {
                            LiveProgressBar(value: progress)
                                .padding(8)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                Text(program.name ?? i18n.t("no_title"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: width, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private var detail: String {
        var parts: [String] = []
        if let channel = program.channelName { parts.append(channel) }
        if let startDate = program.startDate, program.airingProgress(at: now) == nil {
            parts.append([LiveTVFormat.day(startDate), LiveTVFormat.time(startDate)].filter { !$0.isEmpty }.joined(separator: " "))
        } else if let minutes = program.minutesLeft(at: now) {
            parts.append(i18n.t("live:minutes_left", count: minutes, ["count": minutes]))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var artwork: some View {
        let image = ItemImages.program(program)
        RemoteImage(
            url: ItemImages.url(image?.source, client: appState.client, width: 640),
            contentMode: image?.isChannelLogo == true ? .fit : .fill,
            fallbackSymbol: "tv"
        )
        .padding(image?.isChannelLogo == true ? 24 : 0)
        .background(Color.white.opacity(0.06))
    }
}

// MARK: - Channels

private struct LiveTVChannelList: View {
    @ObservedObject var model: LiveTVModel
    let onPlay: (BaseItemDto) -> Void
    let onSelectProgram: (BaseItemDto, BaseItemDto?) -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        List(model.visibleChannels, id: \.id) { channel in
            row(for: channel)
        }
        .listStyle(.plain)
        .refreshable {
            await model.loadChannels()
            await model.loadGuide(force: true)
        }
    }

    private func row(for channel: BaseItemDto) -> some View {
        let (current, next) = model.currentAndNext(for: channel)
        let isFavorite = model.isFavorite(channel)
        return HStack(spacing: 12) {
            Button {
                onPlay(channel)
            } label: {
                HStack(spacing: 12) {
                    Text(channel.channelDisplayNumber ?? "")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                    ChannelLogo(channel: channel)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name ?? "")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let current {
                            Text(current.name ?? "")
                                .font(.caption)
                                .lineLimit(1)
                            HStack(spacing: 8) {
                                Text(current.programTimeRange ?? "")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                if let progress = current.airingProgress(at: model.now) {
                                    LiveProgressBar(value: progress)
                                        .frame(maxWidth: 120)
                                }
                            }
                        } else {
                            Text(i18n.t("live:guide_no_data"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if sizeClass == .regular, let next, let startDate = next.startDate {
                Button {
                    onSelectProgram(next, channel)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(i18n.t("live:up_next")) · \(LiveTVFormat.time(startDate))".uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(next.name ?? "")
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .frame(width: 220, alignment: .leading)
                }
                .buttonStyle(.plain)
            }

            Button {
                model.toggleFavorite(channel)
            } label: {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(isFavorite ? .red : .secondary)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? i18n.t("live:unfavorite_channel") : i18n.t("live:favorite_channel"))
        }
        .contextMenu {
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
