import Foundation

public enum ModCodecError: Error, LocalizedError {
    case fileTooSmall
    case unsupportedFormat(String)
    case corruptedData(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooSmall:
            return "The file is too small to be a valid Amiga .mod module."
        case .unsupportedFormat(let tag):
            return "Unsupported module signature: \"\(tag)\"."
        case .corruptedData(let msg):
            return "Corrupted module data: \(msg)"
        }
    }
}

/// Binary reader & writer for Amiga Soundtracker / NoiseTracker / ProTracker .mod files
/// (4-channel M.K./FLT4/ST15 and multi-channel 6CHN/8CHN/10CH/12CH/16CH variants).
public enum ModCodec {
    /// Detect format signature at offset 1080 (31-sample modules) or fall back to 15-sample Soundtracker.
    private static func detectFormat(data: Data) -> (sampleSlots: Int, channelCount: Int, tag: ModFormatTag, headerSize: Int)? {
        if data.count >= 1084 {
            let tagBytes = data[1080..<1084]
            let tagStr = String(bytes: tagBytes, encoding: .ascii) ?? ""
            switch tagStr {
            case "M.K.": return (31, 4, .mk, 1084)
            case "M!K!", "M&K!", "N.T.", "FEST": return (31, 4, .mkExtended, 1084)
            case "FLT4": return (31, 4, .flt4, 1084)
            case "4CHN", "TDZ4": return (31, 4, .chn4, 1084)
            case "6CHN", "TDZ6": return (31, 6, .chn6, 1084)
            case "8CHN", "TDZ8", "CD81", "OCTA", "OKTA": return (31, 8, .chn8, 1084)
            case "FLT8": return (31, 8, .flt8, 1084)
            case "10CH": return (31, 10, .chn10, 1084)
            case "12CH": return (31, 12, .chn12, 1084)
            case "16CH": return (31, 16, .chn16, 1084)
            default:
                // Generic xCHN or xxCH (e.g. 2CHN..9CHN, 10CH..16CH)
                if tagStr.hasSuffix("CHN"), let ch = Int(tagStr.prefix(1)), ch >= 2 && ch <= 9 {
                    let mapped = ModFormatTag.defaultTag(channelCount: max(4, ch), patternCount: 1)
                    return (31, ch, mapped, 1084)
                }
                if tagStr.hasSuffix("CH"), let ch = Int(tagStr.prefix(2)), ch >= 10 && ch <= 16 {
                    let mapped = ModFormatTag.defaultTag(channelCount: ch, patternCount: 1)
                    return (31, ch, mapped, 1084)
                }
            }
        }

        // Fallback: classic 15-sample Ultimate Soundtracker .mod (600-byte header, no 4-byte tag)
        if data.count >= 600 + 64 * 4 * 4 {
            // Heuristic sanity check: song length (byte 470) must be 1..128 and sample volumes <= 64
            let songLen = Int(data[470])
            if songLen >= 1 && songLen <= 128 {
                var volumesPlausible = true
                for i in 0..<15 {
                    let vol = data[20 + i * 30 + 25]
                    if vol > 64 {
                        volumesPlausible = false
                        break
                    }
                }
                if volumesPlausible {
                    return (15, 4, .soundtracker15, 600)
                }
            }
        }

        return nil
    }

    public static func decode(_ data: Data) throws -> TrackerModule {
        guard data.count >= 600 else {
            throw ModCodecError.fileTooSmall
        }
        guard let format = detectFormat(data: data) else {
            let sig = data.count >= 1084 ? (String(bytes: data[1080..<1084], encoding: .ascii) ?? "????") : "none"
            throw ModCodecError.unsupportedFormat(sig)
        }

        let title = readAsciiString(data: data, offset: 0, length: 20)

        struct RawSampleMeta {
            let name: String
            let byteLength: Int
            let finetune: Int8
            let volume: UInt8
            let loopStart: Int
            let loopLength: Int
        }

        var sampleMetas: [RawSampleMeta] = []
        sampleMetas.reserveCapacity(format.sampleSlots)

        for i in 0..<format.sampleSlots {
            let base = 20 + i * 30
            let name = readAsciiString(data: data, offset: base, length: 22)
            let lengthWords = Int(readUInt16BE(data: data, offset: base + 22))
            let finetuneNibble = data[base + 24] & 0x0F
            let volume = min(64, data[base + 25])
            let loopStartWords = Int(readUInt16BE(data: data, offset: base + 26))
            let loopLenWords = Int(readUInt16BE(data: data, offset: base + 28))

            let byteLength = lengthWords * 2
            var loopStart = loopStartWords * 2
            var loopLength = loopLenWords * 2

            // ProTracker convention: loopLength <= 2 bytes means no loop
            if loopLength <= 2 || byteLength == 0 {
                loopStart = 0
                loopLength = 0
            } else if loopStart >= byteLength {
                loopStart = 0
                loopLength = 0
            } else if loopStart + loopLength > byteLength {
                loopLength = byteLength - loopStart
            }

            sampleMetas.append(RawSampleMeta(
                name: name,
                byteLength: byteLength,
                finetune: PeriodTable.signedFinetune(from: finetuneNibble),
                volume: volume,
                loopStart: loopStart,
                loopLength: loopLength
            ))
        }

        let orderHeaderOffset = 20 + format.sampleSlots * 30
        let rawSongLength = Int(data[orderHeaderOffset])
        let songLength = max(1, min(128, rawSongLength == 0 ? 1 : rawSongLength))
        let rawRestart = Int(data[orderHeaderOffset + 1])
        let restartPos = rawRestart < songLength ? rawRestart : 0

        let orderTableOffset = orderHeaderOffset + 2
        var orders: [Int] = []
        orders.reserveCapacity(songLength)
        var maxPatternIndex = 0

        for i in 0..<128 {
            let patIdx = Int(data[orderTableOffset + i])
            if i < songLength {
                orders.append(patIdx)
            }
            if patIdx > maxPatternIndex && patIdx < 128 {
                maxPatternIndex = patIdx
            }
        }
        // Also ensure we cover at least the max referenced in active orders
        let activeMaxPat = orders.filter { $0 < 128 }.max() ?? 0
        let activePatternCount = activeMaxPat + 1
        var patternCount = max(activeMaxPat, maxPatternIndex) + 1

        let bytesPerPattern = 64 * format.channelCount * 4
        let totalSampleBytes = sampleMetas.reduce(0) { $0 + $1.byteLength }

        // Guard against garbage bytes past songLength in order table inflating patternCount,
        // without dropping active patterns when trailing sample data is truncated at EOF
        // (common on ripped Amiga .mod files).
        let expectedBytes = format.headerSize + patternCount * bytesPerPattern + totalSampleBytes
        if expectedBytes > data.count {
            if patternCount > activePatternCount {
                let activeExpected = format.headerSize + activePatternCount * bytesPerPattern + totalSampleBytes
                if abs(data.count - activeExpected) < abs(data.count - expectedBytes) {
                    patternCount = activePatternCount
                }
            }
            // Only clamp patternCount if the file is literally too short to hold the patterns themselves.
            let maxPatternsInFile = max(1, (data.count - format.headerSize) / bytesPerPattern)
            if patternCount > maxPatternsInFile {
                patternCount = maxPatternsInFile
            }
        }

        // Decode patterns
        var patterns: [Pattern] = []
        patterns.reserveCapacity(patternCount)
        var cursor = format.headerSize

        for _ in 0..<patternCount {
            var pattern = Pattern(channelCount: format.channelCount, rowCount: 64)
            for row in 0..<64 {
                for ch in 0..<format.channelCount {
                    guard cursor + 4 <= data.count else { break }
                    let b0 = data[cursor]
                    let b1 = data[cursor + 1]
                    let b2 = data[cursor + 2]
                    let b3 = data[cursor + 3]
                    cursor += 4

                    let sampleNum = (b0 & 0xF0) | ((b2 & 0xF0) >> 4)
                    let period = (UInt16(b0 & 0x0F) << 8) | UInt16(b1)
                    let effect = b2 & 0x0F
                    let param = b3

                    pattern[row, ch] = PatternCell(
                        period: period,
                        sample: sampleNum,
                        effect: effect,
                        effectParam: param
                    )
                }
            }
            patterns.append(pattern)
        }

        // Clamp orders to valid pattern range
        orders = orders.map { min(max(0, $0), max(0, patterns.count - 1)) }

        // Decode sample PCM data (signed 8-bit)
        var samples: [Sample] = (1...TrackerModule.maxSamples).map { Sample(id: $0) }
        for (idx, meta) in sampleMetas.enumerated() {
            var pcm: [Int8] = []
            if meta.byteLength > 0 && cursor < data.count {
                let avail = min(meta.byteLength, data.count - cursor)
                pcm.reserveCapacity(meta.byteLength)
                for j in 0..<avail {
                    pcm.append(Int8(bitPattern: data[cursor + j]))
                }
                if avail < meta.byteLength {
                    pcm.append(contentsOf: repeatElement(Int8(0), count: meta.byteLength - avail))
                }
                cursor += avail
            }
            samples[idx] = Sample(
                id: idx + 1,
                name: meta.name,
                data: pcm,
                finetune: meta.finetune,
                volume: meta.volume,
                loopStart: meta.loopStart,
                loopLength: meta.loopLength
            )
        }

        return TrackerModule(
            title: title.isEmpty ? "Untitled" : title,
            channelCount: format.channelCount,
            formatTag: format.tag,
            samples: samples,
            orders: orders,
            restartPosition: restartPos,
            patterns: patterns
        )
    }

    public static func encode(_ module: TrackerModule) -> Data {
        var out = Data()
        let channelCount = max(4, min(16, module.channelCount))
        let patternCount = max(1, min(128, module.patterns.count))
        let tag = ModFormatTag.defaultTag(channelCount: channelCount, patternCount: patternCount)

        // 1. Song title (20 bytes)
        out.append(paddedAscii(module.title, length: 20))

        // 2. 31 Sample headers (30 bytes each)
        var alignedSamples: [[Int8]] = []
        alignedSamples.reserveCapacity(TrackerModule.maxSamples)

        for i in 0..<TrackerModule.maxSamples {
            let sample = i < module.samples.count ? module.samples[i] : Sample(id: i + 1)
            out.append(paddedAscii(sample.name, length: 22))

            // .mod sample length is in 16-bit words (max 65535 words = 131070 bytes)
            var pcm = sample.data
            if pcm.count > 131_070 {
                pcm = Array(pcm.prefix(131_070))
            }
            if pcm.count % 2 != 0 {
                pcm.append(0)
            }
            alignedSamples.append(pcm)

            let lenWords = UInt16(pcm.count / 2)
            appendUInt16BE(&out, lenWords)

            let ftNibble = UInt8(PeriodTable.finetuneIndex(from: sample.finetune) & 0x0F)
            out.append(ftNibble)
            out.append(min(64, sample.volume))

            if sample.isLooped && pcm.count >= 4 {
                let startWords = UInt16(min(pcm.count / 2 - 1, sample.loopStart / 2))
                let maxLenWords = (pcm.count / 2) - Int(startWords)
                let loopWords = UInt16(max(1, min(maxLenWords, sample.loopLength / 2)))
                appendUInt16BE(&out, startWords)
                appendUInt16BE(&out, loopWords)
            } else {
                appendUInt16BE(&out, 0)
                appendUInt16BE(&out, 1) // ProTracker convention: loop length = 1 word (2 bytes) for non-looped
            }
        }

        // 3. Song length & restart position
        let orders = Array(module.orders.prefix(128))
        out.append(UInt8(max(1, orders.count)))
        out.append(UInt8(min(127, max(0, module.restartPosition))))

        // 4. 128-byte order table
        for i in 0..<128 {
            if i < orders.count {
                out.append(UInt8(min(patternCount - 1, max(0, orders[i]))))
            } else {
                out.append(0)
            }
        }

        // 5. 4-byte format tag
        out.append(paddedAscii(tag.rawValue, length: 4))

        // 6. Pattern data
        for pIdx in 0..<patternCount {
            let pattern = module.patterns[pIdx]
            for row in 0..<64 {
                for ch in 0..<channelCount {
                    let cell = pattern[row, ch]
                    let sampleNum = min(31, cell.sample)
                    let period = min(4095, cell.period)
                    let b0 = (sampleNum & 0xF0) | UInt8((period >> 8) & 0x0F)
                    let b1 = UInt8(period & 0xFF)
                    let b2 = ((sampleNum & 0x0F) << 4) | (cell.effect & 0x0F)
                    let b3 = cell.effectParam
                    out.append(contentsOf: [b0, b1, b2, b3])
                }
            }
        }

        // 7. Sample PCM data
        for pcm in alignedSamples {
            if !pcm.isEmpty {
                pcm.withUnsafeBytes { rawBuf in
                    out.append(contentsOf: rawBuf)
                }
            }
        }

        return out
    }

    // MARK: - Helpers

    private static func readUInt16BE(data: Data, offset: Int) -> UInt16 {
        guard offset + 1 < data.count else { return 0 }
        return (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    private static func appendUInt16BE(_ data: inout Data, _ value: UInt16) {
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    private static func readAsciiString(data: Data, offset: Int, length: Int) -> String {
        guard offset < data.count else { return "" }
        let end = min(data.count, offset + length)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(end - offset)
        for i in offset..<end {
            let b = data[i]
            if b == 0 { break }
            if b >= 32 && b <= 126 {
                bytes.append(b)
            } else {
                bytes.append(32)
            }
        }
        return (String(bytes: bytes, encoding: .ascii) ?? "").trimmingCharacters(in: .whitespaces)
    }

    private static func paddedAscii(_ string: String, length: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: length)
        let ascii = Array(string.utf8)
        for i in 0..<min(length, ascii.count) {
            let b = ascii[i]
            bytes[i] = (b >= 32 && b <= 126) ? b : 32
        }
        return Data(bytes)
    }
}
