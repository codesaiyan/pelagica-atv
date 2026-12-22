//
//  PlayerTrackOptionKind.swift
//  Pelagica
//

/// What a track panel row does: picks a stream, opens the secondary submenu, opens online
/// subtitle search or goes back.
enum PlayerTrackOptionKind: Equatable {
    case track(Int?)
    case secondaryHeader
    case searchOnline
    case back
}
