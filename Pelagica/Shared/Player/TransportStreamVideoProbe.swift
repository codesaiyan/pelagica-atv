//
//  TransportStreamVideoProbe.swift
//  Pelagica
//

import Foundation

/// Reads the start of an MPEG transport stream and reports the resolution of each H.264 video track, keyed by PID.
///
/// Some live TV sources (Threadfin remuxing an HLS channel, for one) carry every rendition as its own video track.
/// The server's probe only describes one of them and VLC only learns a track's size once it decodes it,
/// so this looks at each track's sequence parameter set instead. VLC uses the PID as a transport stream's track ID.
nonisolated enum TransportStreamVideoProbe {
    struct Track {
        let width: Int
        let height: Int
        var area: Int { width * height }
    }

    @concurrent
    static func probe(url: URL, maxBytes: Int = 16_000_000, timeout: TimeInterval = 12) async -> [Int: Track] {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        guard let (bytes, _) = try? await URLSession.shared.bytes(for: request) else { return [:] }

        var parser = Parser()
        let chunkSize = 188 * 64
        var chunk: [UInt8] = []
        chunk.reserveCapacity(chunkSize)
        var read = 0
        let deadline = Date().addingTimeInterval(timeout)
        do {
            for try await byte in bytes {
                chunk.append(byte)
                read += 1
                guard chunk.count == chunkSize else { continue }
                parser.feed(chunk)
                chunk.removeAll(keepingCapacity: true)
                if parser.isComplete || read >= maxBytes || Date() >= deadline || Task.isCancelled { break }
            }
        } catch {}
        if !chunk.isEmpty { parser.feed(chunk) }
        return parser.tracks
    }

    // MARK: - Transport stream

    struct Parser {
        private(set) var tracks: [Int: Track] = [:]
        private var pmtPIDs: Set<Int> = []
        private var videoPIDs: Set<Int> = []
        private var payloads: [Int: [UInt8]] = [:]
        private var pending: [UInt8] = []

        var isComplete: Bool { !videoPIDs.isEmpty && videoPIDs.allSatisfy { tracks[$0] != nil } }

        mutating func feed(_ data: [UInt8]) {
            pending += data
            var offset = 0
            while pending.count - offset >= 188 {
                guard pending[offset] == 0x47 else {
                    offset += 1
                    continue
                }
                handlePacket(pending[offset..<(offset + 188)])
                offset += 188
            }
            pending.removeFirst(offset)
        }

        private mutating func handlePacket(_ packet: ArraySlice<UInt8>) {
            let p = Array(packet)
            let payloadStart = p[1] & 0x40 != 0
            let pid = Int(p[1] & 0x1F) << 8 | Int(p[2])
            let adaptation = (p[3] >> 4) & 0x3
            var index = 4
            if adaptation == 2 || adaptation == 3 {
                index += 1 + Int(p[4])
            }
            guard adaptation != 2, index < 188 else { return }
            let payload = Array(p[index...])

            if pid == 0 {
                parsePAT(payload, payloadStart: payloadStart)
            } else if pmtPIDs.contains(pid) {
                parsePMT(payload, payloadStart: payloadStart)
            } else if videoPIDs.contains(pid), tracks[pid] == nil {
                appendVideo(payload, pid: pid, payloadStart: payloadStart)
            }
        }

        private func section(_ payload: [UInt8], payloadStart: Bool) -> [UInt8]? {
            guard payloadStart, let pointer = payload.first else { return nil }
            let start = 1 + Int(pointer)
            guard start + 3 <= payload.count else { return nil }
            let length = Int(payload[start + 1] & 0x0F) << 8 | Int(payload[start + 2])
            let end = min(payload.count, start + 3 + length)
            return Array(payload[start..<end])
        }

        private mutating func parsePAT(_ payload: [UInt8], payloadStart: Bool) {
            guard let table = section(payload, payloadStart: payloadStart), table.count >= 12 else { return }
            var i = 8
            while i + 4 <= table.count - 4 {
                let program = Int(table[i]) << 8 | Int(table[i + 1])
                let pid = Int(table[i + 2] & 0x1F) << 8 | Int(table[i + 3])
                if program != 0 { pmtPIDs.insert(pid) }
                i += 4
            }
        }

        private mutating func parsePMT(_ payload: [UInt8], payloadStart: Bool) {
            guard let table = section(payload, payloadStart: payloadStart), table.count >= 16 else { return }
            let programInfoLength = Int(table[10] & 0x0F) << 8 | Int(table[11])
            var i = 12 + programInfoLength
            while i + 5 <= table.count - 4 {
                let streamType = table[i]
                let pid = Int(table[i + 1] & 0x1F) << 8 | Int(table[i + 2])
                let infoLength = Int(table[i + 3] & 0x0F) << 8 | Int(table[i + 4])
                if streamType == 0x1B { videoPIDs.insert(pid) }
                i += 5 + infoLength
            }
        }

        private mutating func appendVideo(_ payload: [UInt8], pid: Int, payloadStart: Bool) {
            var data = payload[...]
            if payloadStart {
                // Skip the PES header
                guard data.count >= 9, data[data.startIndex] == 0, data[data.startIndex + 1] == 0, data[data.startIndex + 2] == 1 else { return }
                let headerLength = 9 + Int(data[data.startIndex + 8])
                guard data.count > headerLength else { return }
                data = data.dropFirst(headerLength)
            } else if payloads[pid] == nil {
                return
            }
            var buffer = payloads[pid] ?? []
            buffer += data
            if let track = Self.findSPS(in: buffer) {
                tracks[pid] = track
                payloads[pid] = nil
            } else {
                // Keep only the tail, enough to hold an SPS split across packets
                payloads[pid] = Array(buffer.suffix(4096))
            }
        }

        /// Finds a complete SPS NAL unit (type 7) and decodes its size.
        private static func findSPS(in buffer: [UInt8]) -> Track? {
            var i = 0
            while i + 4 < buffer.count {
                if buffer[i] == 0, buffer[i + 1] == 0, buffer[i + 2] == 1, buffer[i + 3] & 0x1F == 7 {
                    let start = i + 4
                    var end = start
                    while end + 2 < buffer.count, !(buffer[end] == 0 && buffer[end + 1] == 0 && buffer[end + 2] <= 1) {
                        end += 1
                    }
                    // Without the next start code the SPS may still be cut off
                    guard end + 2 < buffer.count else { return nil }
                    if let track = H264SPS.size(Array(buffer[start..<end])) { return track }
                }
                i += 1
            }
            return nil
        }
    }
}

// MARK: - H.264 sequence parameter set

private enum H264SPS {
    static func size(_ nal: [UInt8]) -> TransportStreamVideoProbe.Track? {
        var reader = BitReader(unescaping: nal)
        guard
            let profile = reader.bits(8),
            reader.bits(16) != nil, // constraint flags and level
            reader.ue() != nil
        else { return nil }

        var chromaFormat = 1
        var separateColourPlane = false
        if [100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135].contains(profile) {
            guard let format = reader.ue() else { return nil }
            chromaFormat = format
            if format == 3 { separateColourPlane = reader.bit() == 1 }
            guard reader.ue() != nil, reader.ue() != nil, reader.bit() != nil, let hasScaling = reader.bit() else { return nil }
            if hasScaling == 1 {
                for list in 0..<(chromaFormat == 3 ? 12 : 8) {
                    guard let present = reader.bit() else { return nil }
                    if present == 1 { skipScalingList(&reader, size: list < 6 ? 16 : 64) }
                }
            }
        }

        guard reader.ue() != nil, let pocType = reader.ue() else { return nil }
        if pocType == 0 {
            guard reader.ue() != nil else { return nil }
        } else if pocType == 1 {
            guard reader.bit() != nil, reader.se() != nil, reader.se() != nil, let cycle = reader.ue() else { return nil }
            for _ in 0..<cycle { guard reader.se() != nil else { return nil } }
        }

        guard
            reader.ue() != nil, // max_num_ref_frames
            reader.bit() != nil, // gaps_in_frame_num_value_allowed_flag
            let widthInMbs = reader.ue(),
            let heightInMapUnits = reader.ue(),
            let frameMbsOnly = reader.bit()
        else { return nil }
        if frameMbsOnly == 0 { _ = reader.bit() }
        _ = reader.bit() // direct_8x8_inference_flag

        var width = (widthInMbs + 1) * 16
        var height = (2 - frameMbsOnly) * (heightInMapUnits + 1) * 16
        if reader.bit() == 1 {
            guard let left = reader.ue(), let right = reader.ue(), let top = reader.ue(), let bottom = reader.ue() else { return nil }
            let arrayType = separateColourPlane ? 0 : chromaFormat
            let subWidth = arrayType == 1 || arrayType == 2 ? 2 : 1
            let subHeight = arrayType == 1 ? 2 : 1
            let cropX = arrayType == 0 ? 1 : subWidth
            let cropY = (arrayType == 0 ? 1 : subHeight) * (2 - frameMbsOnly)
            width -= (left + right) * cropX
            height -= (top + bottom) * cropY
        }
        guard width > 0, height > 0 else { return nil }
        return .init(width: width, height: height)
    }

    private static func skipScalingList(_ reader: inout BitReader, size: Int) {
        var last = 8, next = 8
        for _ in 0..<size where next != 0 {
            guard let delta = reader.se() else { return }
            next = (last + delta + 256) % 256
            last = next == 0 ? last : next
        }
    }
}

private struct BitReader {
    private let bytes: [UInt8]
    private var position = 0

    /// Drops emulation prevention bytes (00 00 03)
    init(unescaping nal: [UInt8]) {
        var out: [UInt8] = []
        out.reserveCapacity(nal.count)
        var zeros = 0
        for byte in nal {
            if zeros >= 2, byte == 3 {
                zeros = 0
                continue
            }
            zeros = byte == 0 ? zeros + 1 : 0
            out.append(byte)
        }
        bytes = out
    }

    mutating func bit() -> Int? {
        guard position < bytes.count * 8 else { return nil }
        let value = Int(bytes[position / 8] >> (7 - UInt8(position % 8))) & 1
        position += 1
        return value
    }

    mutating func bits(_ count: Int) -> Int? {
        var value = 0
        for _ in 0..<count {
            guard let b = bit() else { return nil }
            value = value << 1 | b
        }
        return value
    }

    mutating func ue() -> Int? {
        var zeros = 0
        while true {
            guard let b = bit() else { return nil }
            if b == 1 { break }
            zeros += 1
            if zeros > 31 { return nil }
        }
        guard let rest = bits(zeros) else { return nil }
        return (1 << zeros) - 1 + rest
    }

    mutating func se() -> Int? {
        guard let value = ue() else { return nil }
        return value % 2 == 0 ? -(value / 2) : (value + 1) / 2
    }
}
