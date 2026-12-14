//
//  CachedAsyncImage.swift
//  Pelagica
//

import SwiftUI

/// The three states a card's artwork can be in. Shaped like `AsyncImagePhase` so a call site
/// reads the same as before.
enum CachedImagePhase {
    case empty
    case success(Image)
    case failure

    var image: Image? {
        if case .success(let image) = self { return image }
        return nil
    }
}

/// Artwork from the memory cache first, then the disk store the image session keeps. A card that
/// scrolls back into view draws at once, with no request and no placeholder flash.
struct CachedAsyncImage<Content: View>: View {
    private let url: URL?
    private let content: (CachedImagePhase) -> Content

    @State private var phase: CachedImagePhase = .empty
    /// A cancelled load leaves the card empty and nothing asks again, which is how the home
    /// banner lost its picture: the app rebuilt the home screen while the request was in flight.
    @State private var attempt = 0

    private struct LoadKey: Equatable {
        let url: URL?
        let attempt: Int
    }

    init(url: URL?, @ViewBuilder content: @escaping (CachedImagePhase) -> Content) {
        self.url = url
        self.content = content
        if let url, let cached = ImageMemoryCache.shared.image(for: url) {
            _phase = State(initialValue: .success(Image(uiImage: cached)))
        }
    }

    var body: some View {
        content(phase)
            .task(id: LoadKey(url: url, attempt: attempt)) { await load() }
    }

    private func load() async {
        guard let url else {
            phase = .failure
            return
        }
        if let cached = ImageMemoryCache.shared.image(for: url) {
            phase = .success(Image(uiImage: cached))
            return
        }
        phase = .empty
        let image = await ImageLoader.load(url)
        if Task.isCancelled {
            retry()
            return
        }
        guard let image else {
            phase = .failure
            retry()
            return
        }
        phase = .success(Image(uiImage: image))
    }

    /// Asks once more, up to two times. A failure is usually a cancelled request, not a bad URL.
    private func retry() {
        guard attempt < 2 else { return }
        Task { @MainActor in attempt += 1 }
    }
}
