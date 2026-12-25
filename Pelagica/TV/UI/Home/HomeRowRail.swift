//
//  HomeRowRail.swift
//  Pelagica
//
//  Horizontal row scroll view that returns to the title edge when the first
//  card gets focus.
//

import SwiftUI

struct HomeRowRail<Content: View>: View {
    let isFirstCardFocused: Bool
    let reduceMotion: Bool
    let content: () -> Content

    @State private var scrollPosition = ScrollPosition(edge: .leading)

    init(
        isFirstCardFocused: Bool,
        reduceMotion: Bool,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isFirstCardFocused = isFirstCardFocused
        self.reduceMotion = reduceMotion
        self.content = content
    }

    var body: some View {
        ScrollView(.horizontal) {
            content()
        }
        .scrollIndicators(.hidden)
        .scrollPosition($scrollPosition)
        .scrollClipDisabled()
        .focusSection()
        .onAppear {
            guard isFirstCardFocused else { return }
            scrollToLeading(animated: false)
        }
        .onChange(of: isFirstCardFocused) { _, isFocused in
            guard isFocused else { return }
            scrollToLeading(animated: true)
        }
    }

    private func scrollToLeading(animated: Bool) {
        withAnimation(animated && !reduceMotion ? .smooth(duration: 0.35) : nil) {
            scrollPosition.scrollTo(edge: .leading)
        }
    }
}
