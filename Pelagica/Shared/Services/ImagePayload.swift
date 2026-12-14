//
//  ImagePayload.swift
//  Pelagica
//

import Foundation

/// Whether a downloaded payload is a whole image or only the front of one.
///
/// Jellyfin writes a resized image straight to its final file, so a request that arrives while
/// that box is still being written gets the half-written file with an honest `Content-Length`.
/// The transfer succeeds, and the image decodes at its full size with the lower rows empty, so
/// neither the byte count nor a decode can tell. Only the container's own end marker can.
///
/// Taken from Sodalite, `ImagePayload.swift`.
enum ImagePayload {

    /// True for a payload that carries its format's end marker, and for one whose format has no
    /// cheap marker to look for. False is a refusal, so it is only returned on evidence.
    static func isComplete(_ data: Data) -> Bool {
        // Below any real image's header, so there is nothing to sniff and nothing to trust. A
        // zero-length file is the other shape the same server race produces.
        guard data.count >= 16 else { return false }

        switch format(of: data) {
        case .png:
            return tail(of: data, window: pngTailWindow).contains(subsequence: pngEndChunk)
        case .jpeg:
            return tail(of: data, window: min(jpegTailWindow, data.count / 2)).contains(subsequence: jpegEndOfImage)
        case .gif:
            return data.last == 0x3B
        case .webP:
            return riffLengthIsSatisfied(data)
        case .unknown:
            return true
        }
    }

    // MARK: - Formats

    private enum Format {
        case png, jpeg, gif, webP, unknown
    }

    private static func format(of data: Data) -> Format {
        let head = Array(data.prefix(12))
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if head.starts(with: Array("GIF8".utf8)) { return .gif }
        if head.starts(with: Array("RIFF".utf8)), head.count == 12,
           Array(head[8..<12]) == Array("WEBP".utf8) {
            return .webP
        }
        return .unknown
    }

    /// The IEND chunk, CRC included. A PNG chunk of twelve fixed bytes cannot turn up by chance,
    /// so its window is wide. Some files carry a vendor block after it, so it is not the final byte.
    private static let pngEndChunk: [UInt8] = [0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82]

    /// End Of Image. It cannot occur inside entropy-coded data, where a literal 0xFF is written as
    /// `FF 00`, so it means the end of the file. An embedded EXIF thumbnail ends with one near the
    /// head, which is why the window stays short enough for a cut file not to reach one.
    private static let jpegEndOfImage: [UInt8] = [0xFF, 0xD9]

    private static let pngTailWindow = 64 * 1024
    private static let jpegTailWindow = 16 * 1024

    private static func tail(of data: Data, window: Int) -> [UInt8] {
        Array(data.suffix(window))
    }

    /// A RIFF container states its own payload length in bytes 4..<8, little-endian, counting from
    /// byte 8. A file shorter than that stopped early.
    private static func riffLengthIsSatisfied(_ data: Data) -> Bool {
        guard data.count >= 8 else { return false }
        let start = data.startIndex
        let field = Array(data[start + 4 ..< start + 8])
        let declared = field.reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return UInt64(data.count) >= UInt64(declared) + 8
    }
}

private extension Array where Element == UInt8 {
    func contains(subsequence pattern: [UInt8]) -> Bool {
        guard pattern.count <= count else { return false }
        let first = pattern[0]
        for start in 0...(count - pattern.count) where self[start] == first {
            var matches = true
            for offset in 1..<pattern.count where self[start + offset] != pattern[offset] {
                matches = false
                break
            }
            if matches { return true }
        }
        return false
    }
}
