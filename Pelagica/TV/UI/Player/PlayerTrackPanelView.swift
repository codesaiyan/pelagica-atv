//
//  PlayerTrackPanelView.swift
//  Pelagica
//

import SwiftUI

/// Anchored menu panel in the tvOS system player style, shown above the track buttons.
/// An in-overlay replacement for `Menu`: a system menu takes focus out of this view tree and
/// doesn't reliably hand it back, which leaves the remote's commands with nowhere to go.
struct PlayerTrackPanelView: View {
    let title: String
    let options: [PlayerControlsOverlay.TrackOption]
    let selected: Int?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    let onSelect: (PlayerControlsOverlay.TrackOption) -> Void

    private static let panelWidth: CGFloat = 520
    private static let panelMaxHeight: CGFloat = 620
    private static let panelCornerRadius: CGFloat = 36
    private static let rowCornerRadius: CGFloat = 22

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutSpacing.tight) {
                Text(title)
                    .font(.facts)
                    .foregroundStyle(.textSecondary)
                    .padding(EdgeInsets(
                        top: LayoutSpacing.close, leading: LayoutSpacing.roomy,
                        bottom: LayoutSpacing.tight, trailing: LayoutSpacing.roomy
                    ))
                    .accessibilityAddTraits(.isHeader)
                ForEach(options) { option in
                    Button {
                        onSelect(option)
                    } label: {
                        HStack(spacing: LayoutSpacing.regular) {
                            Image(systemName: "checkmark")
                                .bold()
                                .opacity(option.streamIndex == selected ? 1 : 0)
                                .frame(width: LayoutSpacing.section)
                                .accessibilityHidden(true)
                            Text(option.title)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(TrackOptionButtonStyle())
                    .focused(focusedField, equals: .trackOption(option.streamIndex))
                    .accessibilityAddTraits(option.streamIndex == selected ? .isSelected : [])
                }
            }
            .padding(LayoutSpacing.medium)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(width: Self.panelWidth)
        .frame(maxHeight: Self.panelMaxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if DeviceCapabilities.usesSolidEffects {
                RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                    .fill(Color.black.opacity(0.82))
            } else {
                RoundedRectangle(cornerRadius: Self.panelCornerRadius)
                    .fill(.ultraThinMaterial)
            }
        }
        .clipShape(.rect(cornerRadius: Self.panelCornerRadius))
        .focusEffectDisabled()
        .focusSection()
        .environment(\.colorScheme, .dark)
    }
}
