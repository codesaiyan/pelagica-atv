//
//  PlaybackSession+SkippableSegments.swift
//  Pelagica
//

import Foundation
import Get
import JellyfinAPI

extension PlaybackSession {
    func fetchSkippableSegments() async {
        guard let client, let itemID = currentItem.id else { return }
        do {
            let request = Paths.getItemSegments(
                itemID: itemID,
                includeSegmentTypes: [.intro, .outro, .recap, .commercial]
            )
            let result = try await client.send(request).value
            let segments = result.items ?? []
            guard !segments.isEmpty else {
                introRange = nil
                recapRange = nil
                outroRange = nil
                commercialRanges = []
                return
            }
            func range(_ segment: MediaSegmentDto) -> ClosedRange<TimeInterval>? {
                guard let startTicks = segment.startTicks else { return nil }
                let endTicks = max(startTicks, segment.endTicks ?? startTicks)
                return (Double(startTicks) / 10_000_000) ... (Double(endTicks) / 10_000_000)
            }
            var intro: MediaSegmentDto?
            var recap: MediaSegmentDto?
            var outro: MediaSegmentDto?
            var commercials: [MediaSegmentDto] = []
            for segment in segments {
                switch segment.type {
                case .intro where intro == nil:
                    intro = segment
                case .recap where recap == nil:
                    recap = segment
                case .outro:
                    if (segment.startTicks ?? 0) > (outro?.startTicks ?? 0) { outro = segment }
                case .commercial:
                    commercials.append(segment)
                default:
                    break
                }
            }
            introRange = intro.flatMap(range)
            recapRange = recap.flatMap(range)
            let runtime = currentItem.runTimeTicks.map { Double($0) / 10_000_000 }
            outroRange = outro.flatMap(range).flatMap { NextEpisodePolicy.endCredits($0, runtime: runtime) }
            commercialRanges = commercials
                .sorted { ($0.startTicks ?? 0) < ($1.startTicks ?? 0) }
                .compactMap(range)
        } catch {
        }
    }
}
