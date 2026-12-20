//
//  HomeHeroView.swift
//  Pelagica
//
//  The shared home hero: backdrop, copy, action pills and the auto-advance
//  indicator.
//

import Get
import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

// MARK: - Copy

// MARK: - Actions

struct HomeHeroActionsView: View {
    @Namespace private var actionsNamespace
    let model: MediaBarModel
    let showFavoriteButton: Bool
    let itemCount: Int
    let currentIndex: Int
    let focusedButton: FocusState<HomeHeroButton?>.Binding
    let autoAdvanceStartedAt: Date?
    let onOpenDetails: () -> Void
    let onPrevious: () -> Void
    let onAdvance: () -> Void

    private var buttons: [HomeHeroButton] {
        var result: [HomeHeroButton] = []
        if itemCount > 1 { result.append(.previous) }
        result.append(.details)
        if showFavoriteButton { result.append(.watchlist) }
        if itemCount > 1 { result.append(.next) }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.section) {
            HStack(spacing: LayoutSpacing.none) {
                focusGuard(.leftGuard)
                HStack(spacing: PelagicaTheme.heroPillSpacing) {
                    ForEach(buttons, id: \.self) { button in
                        buttonView(button)
                    }
                }
                focusGuard(.rightGuard)
            }
            .focusScope(actionsNamespace)
            .focusSection()

            if itemCount > 1 {
                HomeShowcasePageIndicator(
                    index: currentIndex,
                    count: itemCount,
                    autoAdvanceStartedAt: autoAdvanceStartedAt
                )
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func focusGuard(_ button: HomeHeroButton) -> some View {
        Color.clear
            .frame(width: 1, height: 1)
            .focusable(itemCount > 1)
            .focused(focusedButton, equals: button)
            .focusEffectDisabled()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func buttonView(_ button: HomeHeroButton) -> some View {
        switch button {
        case .previous:
            heroPill(.previous, action: onPrevious) {
                Label(Strings.Home.previousSlide, systemImage: "chevron.backward")
                    .labelStyle(.iconOnly)
            }

        case .details:
            heroPill(.details, action: onOpenDetails) {
                Label(Strings.Home.details, systemImage: "info.circle")
            }
            .prefersDefaultFocus(true, in: actionsNamespace)

        case .watchlist:
            heroPill(.watchlist, action: model.toggleFavorite) {
                Label(
                    model.isFavorite ? Strings.Home.inWatchlist : Strings.Home.watchlist,
                    systemImage: model.isFavorite ? "heart.fill" : "heart"
                )
                .labelStyle(.iconOnly)
            }
            .disabled(model.isTogglingFavorite)

        case .next:
            heroPill(.next, action: onAdvance) {
                Label(Strings.Home.nextSlide, systemImage: "chevron.forward")
                    .labelStyle(.iconOnly)
            }

        case .leftGuard, .rightGuard:
            EmptyView()
        }
    }

    private func heroPill<Content: View>(
        _ button: HomeHeroButton,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Content
    ) -> some View {
        let selected = focusedButton.wrappedValue == button

        return Button(action: action) {
            label()
                .font(.body)
                .foregroundStyle(selected ? Color.black : Color.white)
                .lineLimit(1)
                .padding(.horizontal, PelagicaTheme.heroPillHorizontalPadding)
                .frame(minWidth: PelagicaTheme.heroPillHeight)
                .frame(height: PelagicaTheme.heroPillHeight)
                .background {
                    ZStack {
                        Capsule()
                            .fill(Color.black.opacity(0.5))
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 2)
                        Capsule()
                            .fill(Color.white)
                            .opacity(selected ? 1 : 0)
                    }
                }
                .clipShape(Capsule())
                .scaleEffect(selected ? PelagicaTheme.heroPillFocusScale : 1)
                .shadow(
                    color: .black.opacity(selected ? (DeviceCapabilities.usesSolidEffects ? 0.20 : 0.30) : 0),
                    radius: selected ? (DeviceCapabilities.usesSolidEffects ? 4 : 14) : 0,
                    y: selected ? (DeviceCapabilities.usesSolidEffects ? 2 : 8) : 0
                )
                .animation(.easeOut(duration: 0.16), value: selected)
                .contentShape(Capsule())
        }
        .buttonStyle(PlainActionButtonStyle())
        .focused(focusedButton, equals: button)
        .focusEffectDisabled()
    }
}

// MARK: - Page indicator
