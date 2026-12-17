//
//  ShelfCache.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// One home row as it is kept on disk: only what the row needs to draw.
nonisolated struct CachedHomeRow: Codable, Sendable {
    let index: Int
    let title: String
    let items: [BaseItemDto]
    let libraryID: String?
    let collectionType: CollectionType?
}

/// The home rows from the last visit, so a cold launch draws them before the server answers.
/// Nothing here is a source of truth: the network answer replaces it as soon as it lands.
nonisolated enum ShelfCache {
    /// Bump when the row shape changes; an old file then misses and is overwritten.
    private static let version = "v1"
    /// Identities kept, each its own file. A file holds one home screen, not one per library.
    private static let identityLimit = 10

    private static var directory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return caches.appendingPathComponent("ShelfCache", isDirectory: true)
    }

    private static func fileURL(server: String, user: String, key: String = "rows") -> URL {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let serverPart = server.addingPercentEncoding(withAllowedCharacters: allowed) ?? "server"
        let userPart = user.addingPercentEncoding(withAllowedCharacters: allowed) ?? "user"
        let keyPart = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "key"
        return directory.appendingPathComponent("\(version)-\(serverPart)-\(userPart)-\(keyPart).json")
    }

    static func loadAsync(server: String, user: String) async -> [CachedHomeRow] {
        await loadJSONAsync([CachedHomeRow].self, key: "rows", server: server, user: user) ?? []
    }

    static func save(_ rows: [CachedHomeRow], server: String, user: String) {
        saveJSON(rows, key: "rows", server: server, user: user)
    }

    /// Any small answer that is worth drawing before the server replies. A newer answer overwrites
    /// the old one; nothing here is a source of truth.
    /// Files above this are not read. The read happens on the main actor for the first frame, and
    /// a huge page costs a decode to show a screen the viewer may never open.
    private static let maxReadBytes = 2_000_000

    /// Reading and decoding happen off the main actor: it is asked for the first frame, and a page
    /// of a large library takes long enough to show.
    static func loadJSONAsync<T: Decodable & Sendable>(
        _ type: T.Type, key: String, server: String, user: String
    ) async -> T? {
        let url = fileURL(server: server, user: user, key: key)
        return await Task.detached(priority: .userInitiated) {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size > 0, size <= maxReadBytes else { return nil }
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }.value
    }

    /// Encode, write and trim happen off the main actor: the trim walks the whole directory, and
    /// the caller is a view model drawing a screen.
    static func saveJSON<T: Encodable & Sendable>(_ value: T, key: String, server: String, user: String) {
        let url = fileURL(server: server, user: user, key: key)
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(value) else { return }
            await Writer.shared.write(data, to: url)
        }
    }

    static func clear() {
        Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// One writer, so two saves in the same pass keep their order and a trim never runs with a
    /// write half done.
    private actor Writer {
        static let shared = Writer()

        func write(_ data: Data, to url: URL) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
            trimToIdentityLimit(keeping: url)
        }
    }

    /// The oldest files go first, so the identity that just wrote always survives.
    private static func trimToIdentityLimit(keeping current: URL) {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: keys
        ) else { return }
        let others = files
            .filter { $0 != current }
            .sorted { lhs, rhs in
                let left = (try? lhs.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
                let right = (try? rhs.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
                return left < right
            }
        for file in others.dropLast(max(identityLimit - 2, 0)) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
