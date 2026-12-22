//
//  PlayerSubtitleSearchView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Remote subtitle search overlay: results and download states. Native SwiftUI focus replaces
/// the reference player's cursor.
struct PlayerSubtitleSearchView: View {
    let state: PlaybackSession.SubtitleSearchState
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onDownload: (RemoteSubtitleInfo) -> Void
    let onRetry: () -> Void

    private static let panelWidth: CGFloat = 1000
    private static let panelHeight: CGFloat = 760
    private static let panelCornerRadius: CGFloat = 28
    private static let rowCornerRadius: CGFloat = 12

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(alignment: .leading, spacing: LayoutSpacing.section) {
                Text(Strings.Player.subtitleSearchTitle)
                    .font(.playerPanelTitle)
                    .foregroundStyle(.white)
                content
            }
            .padding(LayoutSpacing.xxLarge)
            .frame(width: Self.panelWidth, height: Self.panelHeight)
            .background(
                RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                    .fill(.ultraThinMaterial)
            )
            .environment(\.colorScheme, .dark)
        }
        .onAppear {
            Task { @MainActor in
                focusedField.wrappedValue = nil
            }
        }
        .onChange(of: state) { _, newState in
            Task { @MainActor in
                focus(for: newState)
            }
        }
    }

    private func focus(for state: PlaybackSession.SubtitleSearchState) {
        switch state {
        case let .results(results):
            focusedField.wrappedValue = results.isEmpty ? nil : .searchResult(0)
        case .downloadTimedOut:
            focusedField.wrappedValue = .searchRetry
        case .empty, .error, .idle, .loading, .downloading:
            focusedField.wrappedValue = nil
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle, .loading:
            centered {
                ProgressView()
                    .tint(.white)
            }
        case .empty:
            centered {
                VStack(spacing: LayoutSpacing.snug) {
                    Text(Strings.Player.subtitleSearchNoResults)
                        .font(.playerPanelBody)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(Strings.Player.subtitleSearchNoResultsHint)
                        .font(.playerPanelCaption)
                        .foregroundStyle(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, LayoutSpacing.section)
            }
        case let .error(message):
            centered {
                Text(message)
                    .font(.playerPanelBody)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
        case let .downloadTimedOut(_, _, message):
            centered {
                VStack(spacing: LayoutSpacing.section) {
                    Text(message)
                        .font(.playerPanelBody)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                    Button(Strings.Player.subtitleSearchTryAgain, action: onRetry)
                        .buttonStyle(PlayerDialogButtonStyle(
                            destructive: false,
                            horizontalPadding: LayoutSpacing.section
                        ))
                        .focused(focusedField, equals: .searchRetry)
                }
                .padding(.horizontal, LayoutSpacing.section)
            }
        case .downloading:
            centered {
                VStack(spacing: LayoutSpacing.regular) {
                    ProgressView()
                        .tint(.white)
                    Text(Strings.Player.subtitleSearchDownloading)
                        .font(.playerPanelBody)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        case let .results(results):
            ScrollView {
                LazyVStack(spacing: LayoutSpacing.snug) {
                    ForEach(results.enumerated(), id: \.offset) { index, info in
                        let isFocused = focusedField.wrappedValue == .searchResult(index)
                        Button {
                            onDownload(info)
                        } label: {
                            resultRow(info, focused: isFocused)
                        }
                        .buttonStyle(PlainActionButtonStyle())
                        .focusEffectDisabled()
                        .focused(focusedField, equals: .searchResult(index))
                    }
                }
                .padding(.vertical, LayoutSpacing.tight)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func centered<Content: View>(@ViewBuilder _ inner: () -> Content) -> some View {
        inner().frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func resultRow(_ info: RemoteSubtitleInfo, focused: Bool) -> some View {
        HStack(spacing: LayoutSpacing.regular) {
            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                HStack(spacing: LayoutSpacing.snug) {
                    if info.isHashMatch == true {
                        Label(Strings.Player.subtitleSearchExactMatch, systemImage: "checkmark.seal.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.playerPanelCaptionSemibold)
                            .foregroundStyle(focused ? .black : .green)
                    }
                    Text(info.name ?? info.providerName ?? Strings.Item.subtitle)
                        .font(.playerPanelBody)
                        .lineLimit(1)
                        .foregroundStyle(focused ? .black : .white)
                }
                HStack(spacing: LayoutSpacing.medium) {
                    if let provider = info.providerName { Text(provider) }
                    if let language = info.threeLetterISOLanguageName { Text(language.uppercased()) }
                    if let format = info.format { Text(format.uppercased()) }
                }
                .font(.playerPanelCaption)
                .foregroundStyle(focused ? .black.opacity(0.7) : .white.opacity(0.7))
            }
            Spacer(minLength: 0)
            if let downloads = info.downloadCount {
                Label {
                    Text(downloads, format: .number)
                } icon: {
                    Image(systemName: "arrow.down.circle")
                }
                .font(.playerPanelCaption)
                .foregroundStyle(focused ? .black.opacity(0.7) : .white.opacity(0.7))
            }
        }
        .padding(.horizontal, LayoutSpacing.roomy)
        .padding(.vertical, LayoutSpacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Self.rowCornerRadius)
                .fill(focused ? Color.white : Color.white.opacity(0.08))
        )
    }
}
