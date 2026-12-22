//
//  PlayerFloatingPillsView.swift
//  Pelagica
//

import SwiftUI

/// Floating bottom-right player prompts shown while the transport is hidden. The next-episode
/// prompt takes the corner when present; otherwise the skip hint shows there.
struct PlayerFloatingPillsView: View {
    let activeSkipSegment: PlayerControlsOverlay.ActiveSkipSegment?
    let nextEpisode: NextEpisodePrompt?
    let nextEpisodeCountdownProgress: Double?
    let visible: Bool
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onSelect: () -> Void
    let onMoveCommand: (MoveCommandDirection) -> Void

    var body: some View {
        if visible {
            GeometryReader { proxy in
                if let nextEpisode {
                    prompt(nextEpisode, availableWidth: max(0, proxy.size.width - LayoutSpacing.screenEdge * 2))
                } else if let activeSkipSegment {
                    skipHint(activeSkipSegment)
                }
            }
        }
    }

    private func prompt(_ prompt: NextEpisodePrompt, availableWidth: CGFloat) -> some View {
        VStack(spacing: LayoutSpacing.none) {
            Spacer(minLength: 0)
            HStack(spacing: LayoutSpacing.none) {
                Spacer(minLength: 0)
                NextEpisodePillView(
                    prompt: prompt,
                    countdownProgress: nextEpisodeCountdownProgress,
                    availableWidth: availableWidth,
                    action: onSelect
                )
                .focused(focusedField, equals: .nextEpisode)
                .onMoveCommand { direction in
                    onMoveCommand(direction)
                }
            }
            .padding(.bottom, LayoutSpacing.screenEdge)
        }
        .padding(.horizontal, LayoutSpacing.screenEdge)
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .opacity
        ))
    }

    private func skipHint(_ segment: PlayerControlsOverlay.ActiveSkipSegment) -> some View {
        VStack(spacing: LayoutSpacing.none) {
            Spacer(minLength: 0)
            HStack(spacing: LayoutSpacing.none) {
                Spacer(minLength: 0)
                Button {
                    onSelect()
                } label: {
                    PlayerSkipHintView(title: segment.kind.title)
                }
                .buttonStyle(PlainActionButtonStyle())
                .focusEffectDisabled()
                .focused(focusedField, equals: .skip)
                .onMoveCommand { direction in
                    onMoveCommand(direction)
                }
            }
            .padding(.bottom, LayoutSpacing.screenEdge)
        }
        .padding(.horizontal, LayoutSpacing.screenEdge)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
