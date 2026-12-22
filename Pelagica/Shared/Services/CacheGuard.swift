//
//  CacheGuard.swift
//  Pelagica
//

import Foundation
import Nuke

/// Stops an incomplete payload from entering Nuke's disk and memory caches.
final class CacheGuard: ImagePipeline.Delegate {
    @ImagePipelineActor
    func willCache(
        data: Data,
        image: ImageContainer?,
        for request: ImageRequest,
        pipeline: ImagePipeline
    ) async -> Data? {
        ImagePayload.isComplete(data) ? data : nil
    }
}
