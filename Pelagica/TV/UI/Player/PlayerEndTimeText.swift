//
//  PlayerEndTimeText.swift
//  Pelagica
//

import SwiftUI

/// Estimated end time beside the remaining clock, such as `Ends at 0:36`.
struct PlayerEndTimeText: View {
    let clock: PlaybackClock
    let isPaused: Bool

    var body: some View {
        if let endDate = PlaybackEndEstimate.endDate(.init(
            duration: clock.durationSeconds,
            remainingSeconds: clock.remainingSeconds,
            scrubSeconds: clock.scrubSeconds,
            isPaused: isPaused,
            rate: 1,
            sampledAt: clock.remainingSampledAt,
            now: .now
        )) {
            Text(Strings.Common.endsAt(endDate.formatted(.dateTime.hour().minute())))
                .fixedSize()
        }
    }
}
