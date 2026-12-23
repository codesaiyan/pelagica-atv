import Foundation
import JellyfinAPI
import Testing
@testable import Pelagica

@MainActor
struct DetailVersionLabelsTests {
    private func source(id: String, name: String?, height: Int) -> MediaSourceInfo {
        var video = MediaStream(index: 0, type: .video)
        video.width = height * 16 / 9
        video.height = height
        return MediaSourceInfo(id: id, mediaStreams: [video], name: name)
    }

    @Test func testDistinguishingLabelDropsSharedNameWords() {
        let standard = source(id: "hd", name: "Movie 2014 1080p BluRay", height: 1080)
        let ultraHD = source(id: "uhd", name: "Movie 2014 2160p WEB-DL", height: 2160)
        let versions = [standard, ultraHD]
        #expect(DetailVersionLabels.distinguishingLabel(for: ultraHD, among: versions) == "2160p WEB-DL")
        #expect(DetailVersionLabels.distinguishingLabel(for: standard, among: versions) == "1080p BluRay")
    }

    @Test func testDistinguishingLabelFallsBackToDifferingSpecs() {
        let standard = source(id: "hd", name: "Movie", height: 1080)
        let ultraHD = source(id: "uhd", name: "Movie", height: 2160)
        let versions = [standard, ultraHD]
        #expect(DetailVersionLabels.distinguishingLabel(for: standard, among: versions) == "1080p")
        #expect(DetailVersionLabels.distinguishingLabel(for: ultraHD, among: versions) == "4K")
    }

    @Test func testApplyTracksPreservesServerVersionOrder() {
        let standard = source(id: "hd", name: "1080p", height: 1080)
        let ultraHD = source(id: "uhd", name: "4K", height: 2160)
        let model = ItemDetailModel(item: BaseItemDto(id: "movie-1", type: .movie))
        var full = model.item
        full.mediaSources = [standard, ultraHD]

        model.applyTracks(from: full)

        #expect(model.versions.map(\.id) == ["hd", "uhd"])
        #expect(model.selectedVersionID == "hd")
        #expect(model.versionButtonSubtitle == "1080p")
    }
}
