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
    let onMoveDown: () -> Void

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
        .onMoveCommand { direction in
            guard direction == .down, focusedButton.wrappedValue != nil else { return }
            onMoveDown()
        }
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
        Button(action: action) {
            label()
        }
        .buttonStyle(HeroPillButtonStyle())
        .focused(focusedButton, equals: button)
        .focusEffectDisabled()
    }
}

// MARK: - Page indicator
