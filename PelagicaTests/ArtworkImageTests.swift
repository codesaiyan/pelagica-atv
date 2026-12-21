import CoreGraphics
import Foundation
import ImageIO
import Nuke
import Testing
@testable import Pelagica

private struct StubDataLoader: DataLoading {
    let data: Data
    let mimeType: String

    func loadData(
        with request: URLRequest,
        didReceiveData: @escaping @Sendable (Data, URLResponse) -> Void,
        completion: @escaping @Sendable (Error?) -> Void
    ) -> any Cancellable {
        if let url = request.url,
           let response = HTTPURLResponse(
               url: url,
               statusCode: 200,
               httpVersion: "HTTP/1.1",
               headerFields: ["Content-Type": mimeType]
           ) {
            didReceiveData(data, response)
        }
        completion(nil)
        return StubCancellable()
    }
}

private struct StubCancellable: Cancellable {
    func cancel() {}
}

private enum TestImageError: Error {
    case encodeFailed
}

private func makeImageData(type: String, truncated: Bool) throws -> Data {
    let width = 4
    let height = 4
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = try #require(context.makeImage())

    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, type as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw TestImageError.encodeFailed }

    let full = data as Data
    guard truncated else { return full }
    return Data(full.dropLast(type == "public.jpeg" ? 2 : 4))
}

private func makePipeline(data: Data, mimeType: String, directory: URL) throws -> ImagePipeline {
    let dataCache = try DataCache(path: directory)
    return ImagePipeline(delegate: CacheGuard()) { configuration in
        configuration.dataLoader = StubDataLoader(data: data, mimeType: mimeType)
        configuration.imageCache = ImageCache(costLimit: 10_000_000, countLimit: 10)
        configuration.dataCache = dataCache
        configuration.dataCachePolicy = .automatic
        configuration.isAnimatedImageParsingEnabled = false
        configuration.makeImageDecoder = { context in
            CompletenessCheckingDecoder(context: context)
        }
    }
}

@MainActor
@Suite(.serialized)
struct ArtworkImageTests {
    @Test func requestUsesLargestSizeParameterAsThumbnail() throws {
        let urlString = "https://pelagica.test/Items/1/Images/Primary"
            + "?fillWidth=240&maxHeight=320&maxWidth=300"
        let url = try #require(URL(string: urlString))
        let request = try #require(ArtworkImage.request(for: url))
        #expect(request.thumbnail == ImageRequest.ThumbnailOptions(maxPixelSize: 320))

        let unsized = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary"))
        let unsizedRequest = try #require(ArtworkImage.request(for: unsized))
        #expect(unsizedRequest.thumbnail == nil)
        #expect(ArtworkImage.request(for: nil) == nil)
    }

    @Test func sameURLBuildsSameCacheKey() throws {
        let url = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary?maxWidth=300"))
        let first = try #require(ArtworkImage.request(for: url))
        let second = try #require(ArtworkImage.request(for: url))
        let cache = ImagePipeline.shared.cache
        #expect(cache.makeDataCacheKey(for: first) == cache.makeDataCacheKey(for: second))
        #expect(cache.makeImageCacheKey(for: first) == cache.makeImageCacheKey(for: second))

        let smaller = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary?maxWidth=150"))
        let smallerRequest = try #require(ArtworkImage.request(for: smaller))
        #expect(cache.makeDataCacheKey(for: first) != cache.makeDataCacheKey(for: smallerRequest))
    }

    @Test(arguments: [
        ("public.jpeg", "image/jpeg"),
        ("public.png", "image/png")
    ])
    func decoderRejectsTruncatedImage(type: String, mimeType: String) throws {
        let full = try makeImageData(type: type, truncated: false)
        let truncated = try makeImageData(type: type, truncated: true)
        #expect(ImagePayload.isComplete(full))
        #expect(!ImagePayload.isComplete(truncated))

        let url = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary?maxWidth=120"))
        let request = try #require(ArtworkImage.request(for: url))
        let decoder = try #require(CompletenessCheckingDecoder(
            context: ImageDecodingContext(request: request, data: truncated)
        ))
        #expect(throws: IncompleteArtworkError.self) {
            try decoder.decode(truncated)
        }
    }

    @Test(arguments: [
        ("public.jpeg", "image/jpeg"),
        ("public.png", "image/png")
    ])
    func pipelineRejectsTruncatedImageAndKeepsCachesClean(type: String, mimeType: String) async throws {
        let truncated = try makeImageData(type: type, truncated: true)
        let directory = URL.temporaryDirectory.appending(path: "artwork-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let pipeline = try makePipeline(data: truncated, mimeType: mimeType, directory: directory)
        let dataCache = try #require(pipeline.configuration.dataCache as? DataCache)
        let url = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary?maxWidth=120"))
        let request = try #require(ArtworkImage.request(for: url))

        await #expect(throws: (any Error).self) {
            try await pipeline.image(for: request)
        }
        await dataCache.flush()
        #expect(pipeline.cache[request] == nil)
        #expect(dataCache.totalSize == 0)
    }

    @Test(arguments: [
        ("public.jpeg", "image/jpeg"),
        ("public.png", "image/png")
    ])
    func pipelineLoadsCompleteImage(type: String, mimeType: String) async throws {
        let full = try makeImageData(type: type, truncated: false)
        let directory = URL.temporaryDirectory.appending(path: "artwork-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let pipeline = try makePipeline(data: full, mimeType: mimeType, directory: directory)
        let url = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary?maxWidth=120"))
        let request = try #require(ArtworkImage.request(for: url))

        _ = try await pipeline.image(for: request)
        #expect(pipeline.cache[request] != nil)
    }

    @Test func clearAllClearsNukeMemoryAndDiskCaches() async throws {
        let full = try makeImageData(type: "public.png", truncated: false)
        let directory = URL.temporaryDirectory.appending(path: "artwork-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let loaderPipeline = try makePipeline(data: full, mimeType: "image/png", directory: directory)
        let url = try #require(URL(string: "https://pelagica.test/Items/1/Images/Primary?maxWidth=120"))
        let request = try #require(ArtworkImage.request(for: url))
        let image = try await loaderPipeline.image(for: request)

        ImagePipeline.shared.cache[request] = ImageContainer(image: image)
        #expect(ImagePipeline.shared.cache[request] != nil)

        let sharedDataCache = try #require(ImagePipeline.shared.configuration.dataCache as? DataCache)
        let key = "clear-test-\(UUID().uuidString)"
        sharedDataCache.storeData(Data([1, 2, 3]), for: key)
        await sharedDataCache.flush()
        #expect(sharedDataCache.cachedData(for: key) != nil)

        await HTTPCaching.clearAll()
        #expect(ImagePipeline.shared.cache[request] == nil)
        await sharedDataCache.flush()
        #expect(sharedDataCache.cachedData(for: key) == nil)
    }
}
