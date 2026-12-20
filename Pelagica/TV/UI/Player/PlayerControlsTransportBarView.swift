//
//  PlayerControlsTransportBarView.swift
//  Pelagica
//

import Foundation
import SwiftUI

struct PlayerControlsTransportBarView: View {
    let controller: PlayerEngineController
    let trickplay: TrickplayProvider?
    let controlsVisible: Bool
    let holdDirection: MoveCommandDirection?
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    var scrubGeneration: Binding<Int>
    let isSwipeMoveCommand: () -> Bool
    let showControls: () -> Void

    /// Direction of the last left or right jump during playback, shown beside the elapsed time as in the system player.
    @State private var jumpDirection: MoveCommandDirection?
    @State private var jumpGeneration = 0

    private static let jumpIndicatorDuration: Duration = .seconds(1.2)

    var body: some View {
        Button {
            if controller.isScrubbing {
                controller.commitScrub()
            } else if controlsVisible {
                controller.togglePlayPause()
            }
            showControls()
        } label: {
            ScrubberBar(
                clock: controller.clock,
                trickplay: trickplay,
                isFocused: focusedField.wrappedValue == .scrubber,
                isPaused: !controller.isPlaying && !controller.isBuffering,
                holdDirection: holdDirection,
                jumpDirection: jumpDirection
            )
            .opacity(controlsVisible ? 1 : 0)
        }
        .buttonStyle(ScrubberButtonStyle())
        .focused(focusedField, equals: .scrubber)
        .onMoveCommand { direction in
            guard !isSwipeMoveCommand() else { return }
            switch direction {
            case .left:
                handleMove(.left, seconds: -PlayerControlsOverlay.jumpSeconds)
            case .right:
                handleMove(.right, seconds: PlayerControlsOverlay.jumpSeconds)
            default: break
            }
            showControls()
        }
        .task(id: jumpGeneration) {
            guard jumpDirection != nil else { return }
            try? await Task.sleep(for: Self.jumpIndicatorDuration)
            guard !Task.isCancelled else { return }
            jumpDirection = nil
        }
    }

    /// While playing, a press seeks right away. While paused, it moves the scrub position.
    private func handleMove(_ direction: MoveCommandDirection, seconds: TimeInterval) {
        if controller.isPlaying {
            controller.jump(by: seconds)
            jumpDirection = direction
            jumpGeneration += 1
        } else {
            controller.scrub(by: seconds)
            scrubGeneration.wrappedValue += 1
        }
    }
}
