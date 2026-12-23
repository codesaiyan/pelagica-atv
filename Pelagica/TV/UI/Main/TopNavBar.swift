//
//  TopNavBar.swift
//  Pelagica
//
//  Floating glass top navigation: profile, destinations and pinned Settings.
//

import Foundation
import SwiftUI

struct TopNavBar: View {
    enum FocusItem: Hashable {
        case profile
        case tab(MainTab)
    }

    @Binding var selection: MainTab
    let focusedItem: FocusState<FocusItem?>.Binding
    let profileURL: URL?
    let profileName: String
    let onSelectProfile: () -> Void
    let onMoveDown: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let tabs: [MainTab] = [.home, .favorites, .search]

    var body: some View {
        let shape = RoundedRectangle(
            cornerRadius: PelagicaTheme.topBarPanelRadius,
            style: .continuous
        )
        Group {
            if DeviceCapabilities.usesSolidEffects || reduceTransparency {
                bar
                    .background {
                        shape.fill(Color.black.opacity(PelagicaTheme.topBarSolidFillOpacity))
                    }
            } else {
                bar
                    .background {
                        shape.fill(Color.black.opacity(PelagicaTheme.topBarScrimOpacity))
                    }
                    .glassSurface(in: shape)
            }
        }
        .overlay {
            shape.strokeBorder(
                Color.white.opacity(PelagicaTheme.topBarBorderOpacity),
                lineWidth: 1
            )
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, PelagicaTheme.topBarTopMargin)
        .ignoresSafeArea(edges: .top)
        .focusSection()
        .onMoveCommand { direction in
            if direction == .down { onMoveDown() }
        }
    }

    private var bar: some View {
        HStack(spacing: LayoutSpacing.snug) {
            profileButton

            ForEach(tabs, id: \.self) { tab in
                destinationButton(tab)
            }

            settingsButton
        }
        .padding(.horizontal, PelagicaTheme.topBarPanelInset)
        .frame(height: PelagicaTheme.topBarPanelHeight)
    }

    private var profileButton: some View {
        Button(action: onSelectProfile) {
            ProfileImageView(url: profileURL)
                .frame(width: PelagicaTheme.topBarAvatarSize, height: PelagicaTheme.topBarAvatarSize)
                .frame(width: PelagicaTheme.topBarItemHeight, height: PelagicaTheme.topBarItemHeight)
        }
        .buttonStyle(
            ItemStyle(
                isSelected: false,
                horizontalPadding: PelagicaTheme.topBarIconHorizontalPadding,
                verticalPadding: PelagicaTheme.topBarItemPadding
            )
        )
        .focused(focusedItem, equals: .profile)
        .focusEffectDisabled()
        .accessibilityLabel(Text(Strings.Profiles.switchProfile))
        .accessibilityValue(Text(verbatim: profileName))
    }

    private func destinationButton(_ tab: MainTab) -> some View {
        Button {
            selection = tab
        } label: {
            Label(tab.title, systemImage: tab.systemImage)
                .labelStyle(ItemLabelStyle())
                .lineLimit(1)
        }
        .buttonStyle(
            ItemStyle(
                isSelected: selection == tab,
                horizontalPadding: PelagicaTheme.topBarItemHorizontalPadding,
                verticalPadding: PelagicaTheme.topBarItemPadding
            )
        )
        .focused(focusedItem, equals: .tab(tab))
        .focusEffectDisabled()
        .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
    }

    private var settingsButton: some View {
        Button {
            selection = .settings
        } label: {
            Image(systemName: MainTab.settings.systemImage)
                .frame(width: PelagicaTheme.topBarItemHeight, height: PelagicaTheme.topBarItemHeight)
        }
        .buttonStyle(
            ItemStyle(
                isSelected: selection == .settings,
                horizontalPadding: PelagicaTheme.topBarIconHorizontalPadding,
                verticalPadding: PelagicaTheme.topBarItemPadding
            )
        )
        .focused(focusedItem, equals: .tab(.settings))
        .focusEffectDisabled()
        .accessibilityLabel(Text(MainTab.settings.title))
        .accessibilityAddTraits(selection == .settings ? [.isSelected] : [])
    }

    private struct ItemLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: LayoutSpacing.snug) {
                configuration.icon
                configuration.title
                    .padding(.trailing, LayoutSpacing.tight)
            }
        }
    }

    /// Focus fills the item white. The open destination keeps a quiet accent wash.
    private struct ItemStyle: ButtonStyle {
        let isSelected: Bool
        let horizontalPadding: CGFloat
        let verticalPadding: CGFloat

        @Environment(\.isFocused) private var isFocused

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.topBarItem)
                .foregroundStyle(foreground)
                .lineLimit(1)
                .frame(height: PelagicaTheme.topBarItemHeight)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(Capsule(style: .continuous).fill(fill))
        }

        private var foreground: Color {
            if isFocused { return .black }
            return isSelected ? PelagicaTheme.topBarSelectionColor : .white
        }

        private var fill: Color {
            if isFocused { return .white }
            return isSelected
                ? PelagicaTheme.topBarSelectionColor.opacity(PelagicaTheme.topBarSelectedFillOpacity)
                : .clear
        }
    }
}
