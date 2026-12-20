//
//  HomeRowCards.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

let homeCardFocusRing = Color(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255)

private struct HomeCardFocusModifier: ViewModifier {
    let sharedFocus: FocusState<HomeCardFocus?>.Binding?
    let sharedFocusID: HomeCardFocus?
    let localFocus: FocusState<Bool>.Binding

    @ViewBuilder
    func body(content: Content) -> some View {
        if let sharedFocus, let sharedFocusID {
            content.focused(sharedFocus, equals: sharedFocusID)
        } else {
            content.focused(localFocus)
        }
    }
}

// MARK: - Cards

struct PosterCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

struct HomeLandscapeCard: View {
    let item: BaseItemDto
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto) -> Void
    let onSelect: (BaseItemDto) -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?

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

struct SeeAllCard: View {
    let action: () -> Void
    var homeFocus: FocusState<HomeCardFocus?>.Binding?
    var homeFocusID: HomeCardFocus?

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
                    .font(.system(size: 56, weight: .semibold))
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
        }
        .buttonStyle(PlainActionButtonStyle())
        .modifier(HomeCardFocusModifier(sharedFocus: homeFocus, sharedFocusID: homeFocusID, localFocus: $localFocus))
        .focusEffectDisabled()
        .zIndex(isFocused ? 1 : 0)
        .accessibilityLabel(Text("See All"))
    }
}
