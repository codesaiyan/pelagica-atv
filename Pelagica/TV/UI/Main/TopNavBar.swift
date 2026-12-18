//
//  TopNavBar.swift
//  Pelagica
//
//  The floating top bar: a glass capsule with the top-level destinations and
//  the gear pinned to the right. The open destination is a white pill.
//

import SwiftUI

struct TopNavBar: View {
    @Binding var selection: MainTab
    /// Down from the bar, so the page can put focus on its first control.
    var onDown: () -> Void = {}
    /// Reports whether any bar item has focus, so the page can keep focus out of the rows.
    var onFocusChange: (Bool) -> Void = { _ in }
    @State private var focusedItems: Set<Int> = []

    private struct Item: Identifiable {
        let tab: MainTab
        let title: String

        var id: MainTab { tab }
    }

    private let items = [
        Item(tab: .home, title: Strings.Home.title),
        Item(tab: .favorites, title: Strings.Favorites.title),
        Item(tab: .search, title: Strings.Common.search),
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                TopNavItem(
                    title: item.title,
                    isSelected: selection == item.tab,
                    onFocusChange: { setFocused($0, for: index) }
                ) {
                    selection = item.tab
                }
            }

            TopNavItem(
                systemImage: "gearshape",
                isSelected: selection == .settings,
                accessibilityLabel: Strings.Settings.title,
                onFocusChange: { setFocused($0, for: items.count) }
            ) {
                selection = .settings
            }
        }
        .padding(PelagicaTheme.topBarPanelInset)
        .background {
            if DeviceCapabilities.usesSolidEffects {
                Capsule().fill(Color.black.opacity(0.72))
            } else {
                Capsule().fill(.ultraThinMaterial)
            }
        }
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, PelagicaTheme.topBarTopMargin)
        // The bar sits 40 pt from the screen edge, not the safe area edge.
        .ignoresSafeArea(edges: .top)
        .focusSection()
        .onMoveCommand { direction in
            if direction == .down { onDown() }
        }
    }

    private func setFocused(_ focused: Bool, for id: Int) {
        let wasFocused = !focusedItems.isEmpty
        if focused {
            focusedItems.insert(id)
        } else {
            focusedItems.remove(id)
        }
        let isFocused = !focusedItems.isEmpty
        if wasFocused != isFocused {
            onFocusChange(isFocused)
        }
    }
}

/// One pill in the bar. The system focus effect is off, so a focused pill keeps
/// its size and the text next to it never gets covered. Focus fills the pill
/// solid white. The open tab keeps a faint tint.
private struct TopNavItem: View {
    var title: String?
    var systemImage: String?
    let isSelected: Bool
    var accessibilityLabel: String?
    var onFocusChange: (Bool) -> Void = { _ in }
    let action: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Image(systemName: systemImage)
                } else if let title {
                    Text(title)
                }
            }
            .font(.system(size: PelagicaTheme.topBarItemFontSize, weight: .semibold))
            .foregroundStyle(isFocused ? Color.black : Color.white)
            .lineLimit(1)
            .frame(height: PelagicaTheme.topBarItemHeight)
            .padding(.vertical, 8)
            .padding(.horizontal, systemImage == nil ? 16 : 10)
            // Focus is solid white. The open tab is a faint tint.
            .background(Capsule().fill(isFocused ? Color.white : Color.white.opacity(isSelected ? 0.18 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(TopNavButtonStyle())
        .focusEffectDisabled()
        .focused($isFocused)
        .onChange(of: isFocused) { _, focused in
            onFocusChange(focused)
        }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityLabel(Text(accessibilityLabel ?? title ?? ""))
    }
}

private struct TopNavButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
