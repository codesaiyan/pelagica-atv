//
//  HomeRowCards.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

// MARK: - Cards

struct PosterCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?
    var focusInset: CGFloat = 0
    var focusEndInset: CGFloat = 0
    var itemFocus: FocusState<String?>.Binding?
    var itemFocusID: String?
    var focusRequest = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var localFocus: Bool

    private var isFocused: Bool {
        if let homeFocus, let homeFocusID {
            return homeFocus.wrappedValue == homeFocusID
        }
        if let itemFocus, let itemFocusID {
            return itemFocus.wrappedValue == itemFocusID
        }
        return localFocus
    }

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        Button {
            onSelect(item)
        } label: {
            VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
                PosterCardArtwork(
                    item: item,
                    client: client,
                    displayScale: displayScale,
                    isFocused: isFocused
                )
                PosterCardLabels(
                    item: item,
                    isFocused: isFocused,
                    height: height,
                    reduceMotion: reduceMotion
                )
            }
            .frame(width: width, alignment: .leading)
            .padding(.leading, focusInset)
            .padding(.trailing, focusInset + focusEndInset)
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(
            sharedFocus: homeFocus,
            sharedFocusID: homeFocusID,
            localFocus: $localFocus,
            itemFocus: itemFocus,
            itemFocusID: itemFocusID
        ))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .onChange(of: isFocused) { _, focused in
            if focused { onFocus(item) }
        }
        .task(id: focusRequest) {
            guard focusRequest > 0 else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            localFocus = true
        }
    }
}
