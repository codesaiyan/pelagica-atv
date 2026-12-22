//
//  PlayerSubtitleDeletePromptView.swift
//  Pelagica
//

import SwiftUI

/// Confirmation, progress and error prompt for deleting an external subtitle.
struct PlayerSubtitleDeletePromptView: View {
    let state: PlaybackSession.SubtitleDeleteState
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onCancel: () -> Void
    let onDelete: () -> Void
    let onDismissError: () -> Void

    private static let panelWidth: CGFloat = 760
    private static let panelCornerRadius: CGFloat = 28

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: LayoutSpacing.section) {
                content
            }
            .padding(LayoutSpacing.xxLarge)
            .frame(width: Self.panelWidth)
            .background(
                RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                    .fill(.ultraThinMaterial)
            )
            .environment(\.colorScheme, .dark)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .confirm:
            Text(Strings.Player.subtitleDeleteTitle)
                .font(.playerPanelTitle)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            HStack(spacing: LayoutSpacing.regular) {
                Button(Strings.Common.cancel, action: onCancel)
                    .buttonStyle(PlayerDialogButtonStyle(
                        destructive: false,
                        horizontalPadding: LayoutSpacing.large
                    ))
                    .focused(focusedField, equals: .deleteCancel)
                Button(Strings.Player.subtitleDeleteConfirm, action: onDelete)
                    .buttonStyle(PlayerDialogButtonStyle(
                        destructive: true,
                        horizontalPadding: LayoutSpacing.large
                    ))
                    .focused(focusedField, equals: .deleteDelete)
            }
        case .deleting:
            ProgressView()
                .tint(.white)
            Text(Strings.Player.subtitleDeleteDeleting)
                .font(.playerPanelBody)
                .foregroundStyle(.white.opacity(0.7))
        case let .error(message):
            // Select or Menu dismisses the error, like the reference host's confirm path.
            Button(action: onDismissError) {
                Text(message)
                    .font(.playerPanelBody)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(PlainActionButtonStyle())
            .focusEffectDisabled()
            .focused(focusedField, equals: .deleteDismiss)
        }
    }
}
