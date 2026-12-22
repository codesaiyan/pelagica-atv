//
//  PlayerSubtitleDialogsView.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// Remote subtitle search and delete-confirmation overlays layered above the player controls.
struct PlayerSubtitleDialogsView: View {
    let searchVisible: Bool
    let searchState: PlaybackSession.SubtitleSearchState
    let searchLanguage: String
    let deleteState: PlaybackSession.SubtitleDeleteState
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onSelectLanguage: (String) -> Void
    let onDownload: (RemoteSubtitleInfo) -> Void
    let onRetry: () -> Void
    let onCancelDelete: () -> Void
    let onConfirmDelete: () -> Void
    let onDismissError: () -> Void

    private var isDeletePromptVisible: Bool {
        if case .hidden = deleteState { return false }
        return true
    }

    var body: some View {
        Group {
            if searchVisible {
                PlayerSubtitleSearchView(
                    state: searchState,
                    language: searchLanguage,
                    focusedField: focusedField,
                    onSelectLanguage: onSelectLanguage,
                    onDownload: onDownload,
                    onRetry: onRetry
                )
                .transition(.opacity)
                .zIndex(2)
            }

            if isDeletePromptVisible {
                PlayerSubtitleDeletePromptView(
                    state: deleteState,
                    focusedField: focusedField,
                    onCancel: onCancelDelete,
                    onDelete: onConfirmDelete,
                    onDismissError: onDismissError
                )
                .transition(.opacity)
                .zIndex(3)
            }
        }
    }
}
