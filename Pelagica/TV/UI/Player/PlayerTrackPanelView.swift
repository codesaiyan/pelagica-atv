//
//  PlayerTrackPanelView.swift
//  Pelagica
//

import SwiftUI

/// Track menu in the Sodalite player skin, shown above the transport chips.
/// An in-overlay replacement for `Menu`: a system menu takes focus out of this view tree and
/// doesn't reliably hand it back, which leaves the remote's commands with nowhere to go.
struct PlayerTrackPanelView: View {
    let title: String
    let options: [PlayerControlsOverlay.TrackOption]
    let selected: Int?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onSelect: (PlayerControlsOverlay.TrackOption) -> Void

    private static let panelWidth: CGFloat = 560
    private static let panelCornerRadius: CGFloat = 12
    private static let maxVisibleRows = 6

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                ForEach(options) { option in
                    Button {
                        onSelect(option)
                    } label: {
                        HStack(spacing: LayoutSpacing.medium) {
                            Image(systemName: "checkmark")
                                .font(.badge)
                                .opacity(isSelected(option) ? 1 : 0)
                                .frame(width: LayoutSpacing.section)
                                .accessibilityHidden(true)
                            Text(option.title)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(TrackOptionButtonStyle())
                    .focused(focusedField, equals: focusField(for: option.kind))
                    .accessibilityAddTraits(isSelected(option) ? .isSelected : [])
                }
            }
            .padding(LayoutSpacing.snug)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(width: Self.panelWidth)
        .frame(maxHeight: TrackOptionButtonStyle.rowHeight * CGFloat(Self.maxVisibleRows) + LayoutSpacing.regular)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if DeviceCapabilities.usesSolidEffects {
                RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                    .fill(Color.black.opacity(0.82))
            } else {
                RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
            }
        }
        .clipShape(.rect(cornerRadius: Self.panelCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                .strokeBorder(.white.opacity(0.15), lineWidth: 1)
        )
        .focusEffectDisabled()
        .focusSection()
        .environment(\.colorScheme, .dark)
        .accessibilityLabel(title)
    }

    private func isSelected(_ option: PlayerControlsOverlay.TrackOption) -> Bool {
        guard case let .track(index) = option.kind else { return false }
        return index == selected
    }

    private func focusField(for kind: PlayerTrackOptionKind) -> PlayerControlsOverlay.Field {
        switch kind {
        case let .track(index): .trackOption(index)
        case .secondaryHeader: .secondaryHeader
        case .back: .secondaryBack
        }
    }
}
