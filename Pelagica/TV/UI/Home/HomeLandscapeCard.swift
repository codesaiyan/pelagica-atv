//
//  HomeLandscapeCard.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct HomeLandscapeCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?
    var focusInset: CGFloat = 0
    var focusEndInset: CGFloat = 0

    @FocusState private var localFocus: Bool

    private var isFocused: Bool {
        if let homeFocus, let homeFocusID {
            return homeFocus.wrappedValue == homeFocusID
        }
        return localFocus
    }

    private var width: CGFloat { PelagicaTheme.continueWatchingWidth }

    var body: some View {
        Button {
            onSelect(item)
        } label: {
            VStack(alignment: .leading, spacing: LayoutMetrics.cardLabelSpacing) {
                HomeLandscapeCardArtwork(
                    item: item,
                    client: client,
                    displayScale: displayScale,
                    isFocused: isFocused
                )
                HomeLandscapeCardLabels(item: item, isFocused: isFocused)
            }
            .frame(width: width, alignment: .leading)
            .padding(.leading, focusInset)
            .padding(.trailing, focusInset + focusEndInset)
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .onChange(of: isFocused) { _, focused in
            if focused { onFocus(item) }
        }
    }
}
