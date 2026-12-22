//
//  PlayerControlsOverlay+Timers.swift
//  Pelagica
//

import Foundation

/// Clock-backed timers shared by the player control tasks and their tests.
@MainActor
extension PlayerControlsOverlay {
    static func runAutoHide(
        clock: any Clock<Duration>,
        delay: Duration,
        shouldHide: @MainActor () -> Bool,
        hide: @MainActor () -> Void
    ) async {
        try? await clock.sleep(for: delay)
        guard !Task.isCancelled, shouldHide() else { return }
        hide()
    }

    static func runHoldTicks(
        clock: any Clock<Duration>,
        interval: Duration,
        onTick: @MainActor () -> Bool
    ) async {
        while !Task.isCancelled {
            try? await clock.sleep(for: interval)
            guard !Task.isCancelled else { return }
            guard onTick() else { return }
        }
    }

    static func runScrubCommit(
        clock: any Clock<Duration>,
        delay: Duration,
        commit: @MainActor () -> Void
    ) async {
        try? await clock.sleep(for: delay)
        guard !Task.isCancelled else { return }
        commit()
    }

    static func runBurstClear(
        clock: any Clock<Duration>,
        duration: Duration,
        clear: @MainActor () -> Void
    ) async {
        try? await clock.sleep(for: duration)
        guard !Task.isCancelled else { return }
        clear()
    }
}
