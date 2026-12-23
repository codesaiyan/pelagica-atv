//
//  ShelfCache.swift
//  Pelagica
//

import Foundation
import JellyfinAPI

/// The home rows from the last visit, so a cold launch draws them before the server answers.
/// Nothing here is a source of truth: the network answer replaces it as soon as it lands.
nonisolated enum ShelfCache {
    /// Bump when the row shape changes; an old file then misses and is overwritten.
    private static let version = "v1"
    /// Files kept across all keys. The newest survive.
    private static let fileLimit = 10
    /// Total bytes kept across all files; the oldest go first when this is exceeded.
    private static let maxTotalBytes = 10_000_000

    private static var directory: URL {
        URL.cachesDirectory.appending(path: "ShelfCache", directoryHint: .isDirectory)
    }

    private static func fileURL(server: String, user: String, key: String = "rows") -> URL {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let serverPart = server.addingPercentEncoding(withAllowedCharacters: allowed) ?? "server"
        let userPart = user.addingPercentEncoding(withAllowedCharacters: allowed) ?? "user"
        let keyPart = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "key"
        return directory.appending(path: "\(version)-\(serverPart)-\(userPart)-\(keyPart).json")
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
        _ type: T.Type,
        key: String,
        server: String,
        user: String,
        maxAge: TimeInterval? = nil
    ) async -> T? {
        return await Task.detached(priority: .userInitiated) {
            let url = fileURL(server: server, user: user, key: key)
            let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
            let values = try? url.resourceValues(forKeys: keys)
            let size = values?.fileSize ?? 0
            guard size > 0, size <= maxReadBytes else { return nil }
            if let maxAge {
                let modified = values?.contentModificationDate ?? .distantPast
                guard Date().timeIntervalSince(modified) <= maxAge else { return nil }
            }
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }.value
    }

    /// Encode, write and trim happen off the main actor: the trim walks the whole directory, and
    /// the caller is a view model drawing a screen.
    static func saveJSON<T: Encodable & Sendable>(_ value: T, key: String, server: String, user: String) {
        Task.detached(priority: .utility) {
            let url = fileURL(server: server, user: user, key: key)
            guard let data = try? JSONEncoder().encode(value) else { return }
            guard data.count <= maxReadBytes else {
                await Writer.shared.remove(url)
                return
            }
            await Writer.shared.write(data, to: url)
        }
    }

    /// Goes through the same writer as saves, so a clear never runs while a write is in flight.
    static func clear() async {
        await Writer.shared.clear()
    }

    /// Bytes in the ShelfCache folder for the Settings row.
    @concurrent nonisolated static func diskUsage() async -> Int {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys)
        ) else { return 0 }
        return files.reduce(0) { total, file in
            let values = try? file.resourceValues(forKeys: keys)
            guard values?.isRegularFile == true else { return total }
            return total + (values?.fileSize ?? 0)
        }
    }

    private struct TrimEntry {
        let url: URL
        let date: Date
        let size: Int
    }

    /// One writer, so two saves in the same pass keep their order and a trim never runs with a
    /// write half done.
    private actor Writer {
        static let shared = Writer()

        func write(_ data: Data, to url: URL) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
            trimToLimits(keeping: url)
        }

        func remove(_ url: URL) {
            try? FileManager.default.removeItem(at: url)
        }

        func clear() {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// The oldest files go first, so the file that just wrote always survives.
    private static func trimToLimits(keeping current: URL) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys)
        ) else { return }
        var entries = files.map { file -> TrimEntry in
            let values = try? file.resourceValues(forKeys: keys)
            return TrimEntry(
                url: file,
                date: values?.contentModificationDate ?? .distantPast,
                size: values?.fileSize ?? 0
            )
        }
        entries.sort { $0.date < $1.date }
        var totalBytes = entries.reduce(0) { $0 + $1.size }
        while entries.count > fileLimit || totalBytes > maxTotalBytes {
            guard let index = entries.firstIndex(where: { $0.url != current }) else { break }
            let removed = entries.remove(at: index)
            totalBytes -= removed.size
            try? FileManager.default.removeItem(at: removed.url)
        }
    }
}
