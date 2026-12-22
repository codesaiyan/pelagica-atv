//
//  HomeFocusModel.swift
//  Pelagica
//
//  Shared focus state for the home rows. Card focus bumps the count at once
//  so the hero enters browsing mode, and settles the item after a short delay
//  so sweeping along a row does not change the hero on every card.
//

import Foundation
import JellyfinAPI
import Observation

@MainActor
@Observable
final class HomeFocusModel {
    var focusedItem: BaseItemDto?
    private(set) var cardFocusCount = 0

    @ObservationIgnored private var pendingUpdate: Task<Void, Never>?
    private let clock: any Clock<Duration>

    init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    func focus(_ item: BaseItemDto) {
        cardFocusCount += 1
        pendingUpdate?.cancel()
        let clock = self.clock
        pendingUpdate = Task {
            try? await clock.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            focusedItem = item
        }
    }

    func clear() {
        pendingUpdate?.cancel()
        pendingUpdate = nil
        focusedItem = nil
    }
}
