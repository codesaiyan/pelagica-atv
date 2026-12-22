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
    let onDelete: (PlayerControlsOverlay.TrackOption) -> Void

    private static let panelWidth: CGFloat = 560
    private static let panelCornerRadius: CGFloat = 12
    private static let maxVisibleRows = 6
    private static let separatorHeight: CGFloat = 1
    /// A Select press held this long on an external subtitle row asks to delete it.
    private static let holdDuration: TimeInterval = 0.35

    private var headerOptions: [PlayerControlsOverlay.TrackOption] {
        options.filter(\.isPinnedHeader)
    }

    private var scrollOptions: [PlayerControlsOverlay.TrackOption] {
        options.filter { !$0.isPinnedHeader && !$0.isPinnedFooter }
    }

    private var footerOptions: [PlayerControlsOverlay.TrackOption] {
        options.filter(\.isPinnedFooter)
    }

    var body: some View {
        let visibleRows = min(scrollOptions.count, Self.maxVisibleRows)
        VStack(spacing: LayoutSpacing.none) {
            ForEach(headerOptions) { option in
                row(option)
                if option.separatorBelow { separator }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: LayoutSpacing.none) {
                    ForEach(scrollOptions) { option in
                        row(option)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .frame(height: TrackOptionButtonStyle.rowHeight * CGFloat(visibleRows))
            ForEach(footerOptions) { option in
                if option.separatorAbove { separator }
                row(option)
            }
        }
        .frame(width: Self.panelWidth)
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

    @ViewBuilder
    private func row(_ option: PlayerControlsOverlay.TrackOption) -> some View {
        if option.isExternal {
            trackButton(option)
                .onLongPressGesture(minimumDuration: Self.holdDuration) {
                    onDelete(option)
                }
        } else {
            trackButton(option)
        }
    }

    private func trackButton(_ option: PlayerControlsOverlay.TrackOption) -> some View {
        Button {
            onSelect(option)
        } label: {
            TrackOptionRowLabel(option: option, isSelected: isSelected(option))
        }
        .buttonStyle(TrackOptionButtonStyle())
        .focused(focusedField, equals: focusField(for: option.kind))
        .accessibilityAddTraits(isSelected(option) ? .isSelected : [])
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.15))
            .frame(height: Self.separatorHeight)
            .padding(.horizontal, LayoutSpacing.regular)
    }

    private func isSelected(_ option: PlayerControlsOverlay.TrackOption) -> Bool {
        guard case let .track(index) = option.kind else { return false }
        return index == selected
    }

    private func focusField(for kind: PlayerTrackOptionKind) -> PlayerControlsOverlay.Field {
        switch kind {
        case let .track(index): .trackOption(index)
        case .secondaryHeader: .secondaryHeader
        case .searchOnline: .searchOnline
        case .back: .secondaryBack
        }
    }
}

private struct TrackOptionRowLabel: View {
    let option: PlayerControlsOverlay.TrackOption
    let isSelected: Bool

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        HStack(spacing: LayoutSpacing.medium) {
            Text(option.title)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let hint = option.hint {
                Text(hint)
                    .font(.playerPanelHint)
                    .foregroundStyle(isFocused ? .white.opacity(0.7) : .white.opacity(0.4))
            }
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.badge)
            }
        }
    }
}
