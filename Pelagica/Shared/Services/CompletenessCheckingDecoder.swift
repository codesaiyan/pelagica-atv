//
//  CompletenessCheckingDecoder.swift
//  Pelagica
//

import Foundation
import Nuke

/// Rejects a half-written Jellyfin image before Nuke decodes and displays it.
struct CompletenessCheckingDecoder: ImageDecoding {
    private let base: ImageDecoders.Default
    private let checksCompletion: Bool

    init?(context: ImageDecodingContext) {
        guard let base = ImageDecoders.Default(context: context) else { return nil }
        self.base = base
        self.checksCompletion = context.isCompleted
    }

    func decode(_ data: Data) throws -> ImageContainer {
        // Partial downloads have no end marker yet, so only completed payloads are checked.
        if checksCompletion, !ImagePayload.isComplete(data) {
            throw IncompleteArtworkError()
        }
        return try base.decode(data)
    }
}
