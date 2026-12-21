//
//  PlayerClockText.swift
//  Pelagica
//

import SwiftUI

/// Device clock shown in the top-right corner while the player controls are up.
struct PlayerClockText: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened))
                .font(.playerClock)
                .monospacedDigit()
                .foregroundStyle(.white)
        }
    }
}
