//
//  PlayerRestartPolicy.swift
//  Pelagica
//

import Foundation

/// Pure show rule for the transport Restart chip.
nonisolated enum PlayerRestartPolicy {
    static func isVisible(hasStarted: Bool, position: TimeInterval) -> Bool {
        hasStarted && position > 0
    }
}
