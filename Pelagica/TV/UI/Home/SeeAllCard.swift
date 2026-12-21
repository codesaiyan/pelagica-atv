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
                    .fill(Color.white.opacity(0.06))
                Image(systemName: "chevron.right.2")
                    .font(.iconExtraLarge)
                    .foregroundStyle(.white)
            }
            .frame(width: width, height: height)
            .overlay {
                RoundedRectangle(cornerRadius: PelagicaTheme.cardCornerRadius, style: .continuous)
                    .strokeBorder(homeCardFocusRing, lineWidth: 5)
                    .opacity(isFocused ? 1 : 0)
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .padding(.leading, focusInset)
            .padding(.trailing, focusInset + focusEndInset)
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .accessibilityLabel(Text("See All"))
    }
}
