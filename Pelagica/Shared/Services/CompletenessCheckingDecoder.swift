//
//  CompletenessCheckingDecoder.swift
//  Pelagica
//

import Foundation
import Nuke

/// Rejects a half-written Jellyfin image before Nuke decodes and displays it.
struct CompletenessCheckingDecoder: ImageDecoding {
    private let base: ImageDecoders.Default

    init?(context: ImageDecodingContext) {
        guard let base = ImageDecoders.Default(context: context) else { return nil }
        self.base = base
    }

    func decode(_ data: Data) throws -> ImageContainer {
        guard ImagePayload.isComplete(data) else { throw IncompleteArtworkError() }
        return try base.decode(data)
    }
}
