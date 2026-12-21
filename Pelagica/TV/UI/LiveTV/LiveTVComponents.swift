//
//  LiveTVComponents.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ChannelLogoView: View {
    @EnvironmentObject private var appState: AppState
    let channel: BaseItemDto
    var width: CGFloat = 96
    var height: CGFloat = 54

    var body: some View {
        AsyncImage(url: ItemImages.url(ItemImages.channelLogo(channel), client: appState.client, width: Int(width * 2))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else {
                Image(systemName: "tv")
                    .font(.system(size: height * 0.45))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .frame(width: width, height: height)
    }
}

struct LiveProgressBar: View {
    let value: Double
    var height: CGFloat = 6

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
            .font(.system(size: 18, weight: .heavy))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.red, in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(.white)
    }
}

/// A 16:9 program tile for the "On Now" rows.
struct ProgramCard: View {
    @EnvironmentObject private var appState: AppState
    let program: BaseItemDto
    let now: Date
    let action: () -> Void

    private let cornerRadius: CGFloat = 16
    private let width: CGFloat = 420

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button(action: action) {
                artwork
                    .frame(width: width, height: width * 9 / 16)
                    .overlay(alignment: .bottom) {
                        if let progress = program.airingProgress(at: now) {
                            LiveProgressBar(value: progress, height: 6)
                                .padding(14)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                    .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            }
            .buttonStyle(.card)

            VStack(alignment: .leading, spacing: 8) {
                Text(program.name ?? i18n.t("no_title"))
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(width: width, alignment: .leading)
        }
    }

    private var detail: String {
        var parts: [String] = []
        if let channel = program.channelName { parts.append(channel) }
        if let startDate = program.startDate, program.airingProgress(at: now) == nil {
            let day = LiveTVFormat.day(startDate)
            parts.append([day, LiveTVFormat.time(startDate)].filter { !$0.isEmpty }.joined(separator: " "))
        } else if let minutes = program.minutesLeft(at: now) {
            parts.append(i18n.t("live:minutes_left", count: minutes, ["count": minutes]))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var artwork: some View {
        let image = ItemImages.program(program)
        ZStack {
            Color.white.opacity(0.06)
            AsyncImage(url: ItemImages.url(image?.source, client: appState.client, width: 840)) { phase in
                if let loaded = phase.image {
                    if image?.isChannelLogo == true {
                        loaded.resizable().scaledToFit().padding(60)
                    } else {
                        loaded.resizable().scaledToFill()
                    }
                } else {
                    Image(systemName: "tv")
                        .font(.system(size: 44))
                        .foregroundStyle(.white.opacity(0.3))
                }
            }
        }
    }
}

/// A recently watched channel, tuned to directly.
struct RecentChannelCard: View {
    let channel: BaseItemDto
    let now: Date
    let action: () -> Void

    private let cornerRadius: CGFloat = 16

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    ChannelLogoView(channel: channel, width: 88, height: 50)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(channel.name ?? "")
                            .font(.system(size: 22, weight: .semibold))
                        if let number = channel.channelDisplayNumber {
                            Text(number)
                                .font(.system(size: 18, weight: .medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .lineLimit(1)
                }
                Text(channel.currentProgram?.name ?? " ")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                LiveProgressBar(value: channel.currentProgram?.airingProgress(at: now) ?? 0, height: 5)
                    .opacity(channel.currentProgram?.airingProgress(at: now) == nil ? 0 : 1)
            }
            .foregroundStyle(.white)
            .padding(22)
            .frame(width: 360, alignment: .leading)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(.card)
    }
}

/// A capsule that reads as selected when it's the active choice of a group.
struct LiveTVSegmentButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        SegmentBody(configuration: configuration, isSelected: isSelected)
    }

    private struct SegmentBody: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.system(size: 26, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(isSelected ? .black : .white)
                .padding(.horizontal, 30)
                .frame(height: 66)
                .background(Capsule().fill(isSelected ? Color(white: 0.9) : .white.opacity(0.08)))
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: 33)
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.04 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}

/// A full-width list row that lights up when focused.
struct LiveTVRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isFocused) private var isFocused
        private let cornerRadius: CGFloat = 18

        var body: some View {
            configuration.label
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(Color.white.opacity(isFocused ? 0.16 : 0.06))
                )
                .pelagicaFocusRing(isFocused: isFocused, cornerRadius: cornerRadius)
                .scaleEffect(configuration.isPressed ? 0.99 : (isFocused ? 1.01 : 1))
                .animation(.easeOut(duration: 0.14), value: isFocused)
        }
    }
}

/// A placeholder shown instead of a section that has nothing to show.
struct LiveTVMessage: View {
    let title: String
    let description: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: systemImage)
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.4))
            Text(title)
                .font(.system(size: 36, weight: .bold))
            Text(description)
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
        .focusable()
    }
}
