//
//  VideoPlayerView.swift
//  Pelagica
//

import AetherEngine
import JellyfinAPI
import LazyState
import SwiftUI

struct VideoPlayerView: View {
    @Environment(AppState.self) private var appState
    @Environment(SubtitleStyleStore.self) private var subtitleStyleStore
    @Environment(\.dismiss) private var dismiss

    @LazyState private var session: PlaybackSession

    init(target: PlaybackTarget) {
        _session = LazyState {
            PlaybackSession(
                item: target.item,
                startTicks: target.startTicks,
                mediaSourceID: target.mediaSourceID,
                audioStreamIndex: target.audioStreamIndex,
                subtitleOverride: target.subtitleOverride,
                queue: target.queue,
                queueIndex: target.queueIndex
            )
        }
    }

    var body: some View {
        let stage = VideoPlayerStage.stage(
            didFailToResolve: session.didFailToResolve,
            isLoaded: session.isLoaded
        )
        ZStack {
            Color.black.ignoresSafeArea()

            if let engine = session.controller.engine {
                AetherPlayerSurface(engine: engine)
                    .ignoresSafeArea()
            }

            SubtitleOverlay(controller: session.controller, style: subtitleStyleStore.style)
                .ignoresSafeArea()

            switch stage {
            case .failed:
                VStack(spacing: LayoutSpacing.section) {
                    Text(Strings.Player.playbackdecodeerrorfailed)
                        .font(.title2)
                        .foregroundStyle(.white)
                    Button(Strings.Common.close) { dismiss() }
                }
            case .controls:
                PlayerControlsOverlay(
                    controller: session.controller,
                    title: session.title,
                    subtitle: session.subtitle,
                    overview: session.currentItem.overview,
                    audioStreams: session.audioStreams,
                    selectedAudioIndex: session.selectedAudioStreamIndex,
                    subtitleStreams: session.subtitleStreams,
                    selectedSubtitleIndex: session.selectedSubtitleStreamIndex,
                    supportsSubtitleSearch: session.supportsSubtitleSearch,
                    secondarySubtitleCandidates: session.secondarySubtitleCandidates,
                    selectedSecondarySubtitleIndex: session.selectedSecondarySubtitleStreamIndex,
                    subtitleSearchVisible: session.subtitleSearchVisible,
                    subtitleSearchState: session.subtitleSearchState,
                    subtitleSearchLanguage: session.subtitleSearchLanguage,
                    subtitleDeleteState: session.subtitleDeleteState,
                    introRange: session.introRange,
                    outroRange: session.outroRange,
                    recapRange: session.recapRange,
                    commercialRanges: session.commercialRanges,
                    scrubPreview: session.scrubPreview,
                    playbackInfo: session.playbackInfo,
                    nextEpisode: session.activeNextEpisodePrompt,
                    nextEpisodeCountdownProgress: session.nextEpisodeCountdownProgress,
                    upscaleToggleState: session.upscaleToggleState,
                    onToggleUpscaling: { session.toggleUpscaling() },
                    onSelectAudio: session.selectAudioTrack,
                    onSelectSubtitle: session.selectSubtitleTrack,
                    onSelectSecondarySubtitle: session.selectSecondarySubtitleTrack,
                    onPresentSubtitleSearch: { session.presentSubtitleSearch() },
                    onDismissSubtitleSearch: { session.dismissSubtitleSearch() },
                    onSelectSubtitleSearchLanguage: { session.setSubtitleSearchLanguage($0) },
                    onDownloadRemoteSubtitle: { info in
                        Task { await session.downloadRemoteSubtitle(info) }
                    },
                    onRetrySubtitleDownload: {
                        Task { await session.retryTimedOutSubtitleDownload() }
                    },
                    onRequestSubtitleDelete: { session.requestSubtitleDeletion(streamIndex: $0) },
                    onConfirmSubtitleDelete: { session.confirmSubtitleDeletion() },
                    onDismissSubtitleDelete: { session.dismissSubtitleDeletionPrompt() },
                    onPlayNextEpisode: { session.advanceToNextItem() },
                    onCancelNextEpisode: { session.cancelNextEpisode() },
                    onClose: { dismiss() }
                )
            case .loading:
                ProgressView()
                    .tint(.white)
            }
        }
        .remoteMessageOverlay()
        // Only reached while the controls are not on screen: they handle Menu themselves.
        .onExitCommand { dismiss() }
        .onAppear { session.bind(appState: appState) }
        .onDisappear { session.end() }
        .onChange(of: session.isFinished) { _, isFinished in
            if isFinished { dismiss() }
        }
        .task(id: session.currentItem.id) {
            session.bind(appState: appState)
            await session.loadCurrentItem()
        }
        .task(id: session.currentMediaSourceID) {
            await session.loadTrickplay()
        }
    }
}
