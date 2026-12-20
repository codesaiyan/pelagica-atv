//
//  PlayerControlsTransportBarView.swift
//  Pelagica
//

import SwiftUI

struct PlayerControlsTransportBarView<TrackMenus: View>: View {
    let controller: PlayerEngineController
    let trickplay: TrickplayProvider?
    let controlsVisible: Bool
    var focusedField: FocusState<PlayerControlsOverlay.Field?>.Binding
    var scrubGeneration: Binding<Int>
    let isSwipeMoveCommand: () -> Bool
    let showControls: () -> Void
    @ViewBuilder let trackMenus: () -> TrackMenus

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutSpacing.section) {
            Button {
                if controller.isScrubbing {
                    controller.commitScrub()
                } else if controlsVisible {
                    controller.togglePlayPause()
                }
                showControls()
            } label: {
                ScrubberBar(clock: controller.clock, trickplay: trickplay)
                    .opacity(controlsVisible ? 1 : 0)
            }
            .buttonStyle(ScrubberButtonStyle())
            .focused(focusedField, equals: .scrubber)
            .onMoveCommand { direction in
                guard !isSwipeMoveCommand() else { return }
                switch direction {
                case .left:
                    controller.scrub(by: -PlayerControlsOverlay.jumpSeconds)
                    scrubGeneration.wrappedValue += 1
                case .right:
                    controller.scrub(by: PlayerControlsOverlay.jumpSeconds)
                    scrubGeneration.wrappedValue += 1
                default: break
                }
                showControls()
            }

            if controlsVisible {
                trackMenus()
                    .transition(.opacity)
            }
        }
    }
}
