//
//  PlayerLoadTracks.swift
//  Pelagica
//

import AetherEngine
import AVFoundation
import Combine
import JellyfinAPI
import Observation

struct PlayerLoadTracks {
    let mediaStreams: [MediaStream]
    let audioStream: MediaStream?
    let subtitle: PlayerEngineController.SubtitleSelection
}
