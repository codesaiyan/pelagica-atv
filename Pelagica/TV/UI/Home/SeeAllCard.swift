//
//  SeeAllCard.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct SeeAllCard: View {
    let action: () -> Void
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

    private var width: CGFloat { PelagicaTheme.posterWidth }
    private var height: CGFloat { width / PelagicaTheme.posterAspectRatio }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
                    .fill(Color.white.opacity(isFocused ? 0.12 : 0.06))
                VStack(spacing: LayoutSpacing.medium) {
                    Image(systemName: "square.grid.2x2")
                        .font(.iconDisplay)
                    Text(Strings.Home.seeAll)
                        .font(.tileTitle)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, LayoutSpacing.medium)
                }
                .foregroundStyle(Color.white.opacity(isFocused ? 1 : 0.7))
            }
            .frame(width: width, height: height)
            .overlay {
                RoundedRectangle(
                    cornerRadius: PelagicaTheme.cardCornerRadius + PelagicaTheme.cardFocusRingOutset,
                    style: .continuous
                )
                .strokeBorder(PelagicaTheme.cardFocusRingColor, lineWidth: PelagicaTheme.cardFocusRingWidth)
                .padding(-PelagicaTheme.cardFocusRingOutset)
                .cardFocusRingHalo()
                .opacity(isFocused ? 1 : 0)
            }
            .scaleEffect(isFocused ? PelagicaTheme.cardFocusScale : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .padding(.leading, focusInset)
            .padding(.trailing, focusInset + focusEndInset)
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .accessibilityLabel(Text(Strings.Home.seeAll))
    }
}
