//
//  PlayerTrackPanelContainer.swift
//  Pelagica
//

import SwiftUI

/// Positions the track panel above the transport chips.
struct PlayerTrackPanelContainer: View {
    let panel: PlayerControlsOverlay.TrackPanel
    let options: [PlayerControlsOverlay.TrackOption]
    let selected: Int?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onSelect: (PlayerControlsOverlay.TrackOption) -> Void
    let onDelete: (PlayerControlsOverlay.TrackOption) -> Void

    var body: some View {
        HStack(spacing: LayoutSpacing.none) {
            Spacer(minLength: 0)
            PlayerTrackPanelView(
                title: panel.title,
                options: options,
                selected: selected,
                focusedField: focusedField,
                onSelect: onSelect,
                onDelete: onDelete
            )
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
        .padding(.bottom, LayoutSpacing.medium)
    }
}
