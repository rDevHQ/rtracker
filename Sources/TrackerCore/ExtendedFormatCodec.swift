import Foundation

/// Unified module loader supporting classic Amiga `.mod`, OctaMED `.med` (MMD0/MMD1),
/// FastTracker II `.xm`, and Scream Tracker 3 `.s3m`.
public enum ModuleLoader {
    public static func decode(_ data: Data) throws -> TrackerModule {
        // 1. Check for Amiga OctaMED (.med) MMD0 / MMD1 signature
        if data.count >= 52 {
            let head = String(bytes: data[0..<4], encoding: .ascii)
            if head == "MMD0" || head == "MMD1" {
                return try decodeOctaMED(data, isMMD1: head == "MMD1")
            }
        }

        // 2. Check for FastTracker II (.xm) signature: "Extended Module: "
        if data.count >= 60,
           String(bytes: data[0..<17], encoding: .ascii) == "Extended Module: " {
            return try decodeXM(data)
        }

        // 3. Check for Scream Tracker 3 (.s3m) signature: "SCRM" at offset 44
        if data.count >= 96,
           String(bytes: data[44..<48], encoding: .ascii) == "SCRM" {
            return try decodeS3M(data)
        }

        // 4. Default to classic Amiga .mod
        return try ModCodec.decode(data)
    }

    // MARK: - Amiga OctaMED (.med MMD0 / MMD1) Importer

    private static func decodeOctaMED(_ data: Data, isMMD1: Bool) throws -> TrackerModule {
        let songOffset = Int(readBE32(data, offset: 8))
        let blockArrOffset = Int(readBE32(data, offset: 16))
        let sampleArrOffset = Int(readBE32(data, offset: 24))
        let expDataOffset = Int(readBE32(data, offset: 32))

        guard songOffset > 0 && songOffset + 788 <= data.count else {
            throw ModCodecError.corruptedData("Invalid OctaMED song header offset.")
        }

        // MMD0song: 63 sample headers (8 bytes each = 504 bytes)
        struct MedSampleMeta {
            let rep: Int
            let replen: Int
            let svol: UInt8
        }
        var sampleMetas: [MedSampleMeta] = []
        for i in 0..<TrackerModule.maxSamples {
            let base = songOffset + i * 8
            let rep = Int(readBE16(data, offset: base)) * 2
            let replen = Int(readBE16(data, offset: base + 2)) * 2
            let svol = min(64, data[base + 7])
            sampleMetas.append(MedSampleMeta(rep: rep, replen: replen, svol: svol))
        }

        let numBlocks = max(1, min(128, Int(readBE16(data, offset: songOffset + 504))))
        let songLen = max(1, min(128, Int(readBE16(data, offset: songOffset + 506))))
        var orders: [Int] = []
        for i in 0..<songLen {
            let pat = Int(data[songOffset + 508 + i])
            orders.append(min(numBlocks - 1, pat))
        }
        if orders.isEmpty { orders = [0] }

        let defTempo = Int(readBE16(data, offset: songOffset + 764))
        let tempo2 = max(1, min(31, Int(data[songOffset + 769])))
        let bpm = max(32, min(255, defTempo > 32 ? defTempo : 125))
        let numSamples = min(TrackerModule.maxSamples, Int(data[songOffset + 787]))

        // Optional song name & sample names from MMD0exp
        var title = "OctaMED Module"
        var expSampleNames: [String] = Array(repeating: "", count: TrackerModule.maxSamples)
        if expDataOffset > 0 && expDataOffset + 52 <= data.count {
            let songNameOffset = Int(readBE32(data, offset: expDataOffset + 44))
            let songNameLen = Int(readBE32(data, offset: expDataOffset + 48))
            if songNameOffset > 0 && songNameLen > 0 && songNameOffset + songNameLen <= data.count {
                let parsed = readAscii(data, offset: songNameOffset, length: min(20, songNameLen))
                if !parsed.isEmpty { title = parsed }
            }
            let instInfoOff = Int(readBE32(data, offset: expDataOffset + 20))
            let instInfoEntries = Int(readBE16(data, offset: expDataOffset + 24))
            let instInfoEntrySize = Int(readBE16(data, offset: expDataOffset + 26))
            if instInfoOff > 0 && instInfoEntrySize >= 40 {
                for i in 0..<min(TrackerModule.maxSamples, instInfoEntries) {
                    let off = instInfoOff + i * instInfoEntrySize
                    if off + 40 <= data.count {
                        expSampleNames[i] = readAscii(data, offset: off, length: 22)
                    }
                }
            }
        }

        // Decode Blocks / Patterns
        var detectedChannels = 4
        var patterns: [Pattern] = []
        for b in 0..<numBlocks {
            guard blockArrOffset + b * 4 + 4 <= data.count else {
                patterns.append(Pattern(channelCount: detectedChannels))
                continue
            }
            let blkOff = Int(readBE32(data, offset: blockArrOffset + b * 4))
            guard blkOff > 0 && blkOff + (isMMD1 ? 8 : 2) <= data.count else {
                patterns.append(Pattern(channelCount: detectedChannels))
                continue
            }

            let numTracks: Int
            let numLines: Int
            let noteDataOff: Int
            if isMMD1 {
                numTracks = max(1, min(16, Int(readBE16(data, offset: blkOff))))
                numLines = max(1, min(256, Int(readBE16(data, offset: blkOff + 2)) + 1))
                noteDataOff = blkOff + 8
            } else {
                numTracks = max(1, min(16, Int(data[blkOff])))
                numLines = max(1, min(256, Int(data[blkOff + 1]) + 1))
                noteDataOff = blkOff + 2
            }
            detectedChannels = max(detectedChannels, min(16, max(4, numTracks)))

            var pat = Pattern(channelCount: detectedChannels, rowCount: 64)
            let bytesPerNote = isMMD1 ? 4 : 3
            var p = noteDataOff

            for row in 0..<numLines {
                for ch in 0..<numTracks {
                    guard p + bytesPerNote <= data.count else { break }
                    let noteVal: Int
                    let instVal: UInt8
                    let fxVal: UInt8
                    let prmVal: UInt8

                    if isMMD1 {
                        noteVal = Int(data[p] & 0x7F)
                        instVal = data[p + 1] & 0x3F
                        fxVal = data[p + 2] & 0x0F
                        prmVal = data[p + 3]
                    } else {
                        let b0 = data[p]
                        let b1 = data[p + 1]
                        let b2 = data[p + 2]
                        noteVal = Int(b0 & 0x3F)
                        instVal = ((b0 & 0xC0) >> 2) | ((b1 & 0xF0) >> 4)
                        fxVal = b1 & 0x0F
                        prmVal = b2
                    }
                    p += bytesPerNote

                    if row < 64 && ch < detectedChannels {
                        var period: UInt16 = 0
                        if noteVal >= 1 && noteVal <= 36 {
                            period = PeriodTable.period(forNoteIndex: noteVal - 1)
                        } else if noteVal > 36 {
                            period = PeriodTable.period(forNoteIndex: min(35, (noteVal - 1) % 36))
                        }
                        pat[row, ch] = PatternCell(
                            period: period,
                            sample: min(31, instVal),
                            effect: fxVal,
                            effectParam: prmVal
                        )
                    }
                }
            }
            patterns.append(pat)
        }

        // Ensure all patterns share detectedChannels
        for i in patterns.indices {
            patterns[i].resizeChannels(to: detectedChannels)
        }

        // Decode 8-bit PCM Samples
        var samples: [Sample] = (1...TrackerModule.maxSamples).map { Sample(id: $0) }
        if sampleArrOffset > 0 {
            for i in 0..<numSamples {
                guard sampleArrOffset + i * 4 + 4 <= data.count else { break }
                let smpOff = Int(readBE32(data, offset: sampleArrOffset + i * 4))
                guard smpOff > 0 && smpOff + 6 <= data.count else { continue }
                let length = min(131_070, Int(readBE32(data, offset: smpOff)))
                let smpType = Int16(bitPattern: readBE16(data, offset: smpOff + 4))
                // Type 0 = standard 8-bit signed PCM sample
                guard smpType == 0, length > 0 else { continue }
                let pcmStart = smpOff + 6
                let avail = min(length, max(0, data.count - pcmStart))
                var pcm: [Int8] = []
                pcm.reserveCapacity(avail)
                for j in 0..<avail {
                    pcm.append(Int8(bitPattern: data[pcmStart + j]))
                }
                let meta = sampleMetas[i]
                let hasLoop = meta.replen > 2 && meta.rep < pcm.count
                samples[i] = Sample(
                    id: i + 1,
                    name: expSampleNames[i].isEmpty ? String(format: "MED Smp %02X", i + 1) : expSampleNames[i],
                    data: pcm,
                    volume: meta.svol,
                    loopStart: hasLoop ? meta.rep : 0,
                    loopLength: hasLoop ? min(pcm.count - meta.rep, meta.replen) : 0
                )
            }
        }

        return TrackerModule(
            title: title,
            channelCount: detectedChannels,
            formatTag: ModFormatTag.defaultTag(channelCount: detectedChannels, patternCount: patterns.count),
            samples: samples,
            orders: orders,
            patterns: patterns,
            initialSpeed: tempo2,
            initialBPM: bpm
        )
    }

    // MARK: - FastTracker II (.xm) Importer

    private static func decodeXM(_ data: Data) throws -> TrackerModule {
        let title = readAscii(data, offset: 17, length: 20)
        let headerSize = Int(readLE32(data, offset: 60))
        let songLength = max(1, min(128, Int(readLE16(data, offset: 64))))
        let restartPos = Int(readLE16(data, offset: 66))
        let rawChannels = Int(readLE16(data, offset: 68))
        let channelCount = max(4, min(16, rawChannels))
        let numPatterns = max(1, min(128, Int(readLE16(data, offset: 70))))
        let numInstruments = min(TrackerModule.maxSamples, Int(readLE16(data, offset: 72)))
        let defaultSpeed = max(1, min(31, Int(readLE16(data, offset: 76))))
        let defaultBPM = max(32, min(255, Int(readLE16(data, offset: 78))))

        var orders: [Int] = []
        for i in 0..<songLength {
            guard 80 + i < data.count else { break }
            orders.append(min(numPatterns - 1, Int(data[80 + i])))
        }
        if orders.isEmpty { orders = [0] }

        var cursor = 60 + headerSize
        var patterns: [Pattern] = []

        for _ in 0..<numPatterns {
            guard cursor + 9 <= data.count else {
                patterns.append(Pattern(channelCount: channelCount))
                continue
            }
            let patHeaderLen = Int(readLE32(data, offset: cursor))
            let rowCount = max(1, min(256, Int(readLE16(data, offset: cursor + 5))))
            let packedSize = Int(readLE16(data, offset: cursor + 7))
            cursor += patHeaderLen

            var pat = Pattern(channelCount: channelCount, rowCount: 64)
            let endPos = min(data.count, cursor + packedSize)
            var p = cursor

            if packedSize > 0 {
                for row in 0..<rowCount {
                    for ch in 0..<rawChannels {
                        guard p < endPos else { break }
                        let lead = data[p]
                        var noteByte: UInt8 = 0
                        var instByte: UInt8 = 0
                        var volByte: UInt8 = 0
                        var fxByte: UInt8 = 0
                        var paramByte: UInt8 = 0

                        if (lead & 0x80) != 0 {
                            p += 1
                            if (lead & 0x01) != 0 && p < endPos { noteByte = data[p]; p += 1 }
                            if (lead & 0x02) != 0 && p < endPos { instByte = data[p]; p += 1 }
                            if (lead & 0x04) != 0 && p < endPos { volByte = data[p]; p += 1 }
                            if (lead & 0x08) != 0 && p < endPos { fxByte = data[p]; p += 1 }
                            if (lead & 0x10) != 0 && p < endPos { paramByte = data[p]; p += 1 }
                        } else {
                            noteByte = lead; p += 1
                            if p < endPos { instByte = data[p]; p += 1 }
                            if p < endPos { volByte = data[p]; p += 1 }
                            if p < endPos { fxByte = data[p]; p += 1 }
                            if p < endPos { paramByte = data[p]; p += 1 }
                        }

                        if row < 64 && ch < channelCount {
                            var period: UInt16 = 0
                            if noteByte >= 1 && noteByte <= 96 {
                                // XM note 37 = C-3 (ProTracker C-1 is note 37-24 = 13 -> map C-3..B-5 into C-1..B-3)
                                let ptIdx = max(0, min(35, Int(noteByte) - 37))
                                period = PeriodTable.period(forNoteIndex: ptIdx)
                            }
                            var fx = fxByte & 0x0F
                            var prm = paramByte
                            // Convert XM volume column (0x10..0x50) to ProTracker Cxx if no effect is set
                            if fx == 0 && prm == 0 && volByte >= 0x10 && volByte <= 0x50 {
                                fx = 0xC
                                prm = volByte - 0x10
                            }
                            pat[row, ch] = PatternCell(
                                period: period,
                                sample: min(31, instByte),
                                effect: fx,
                                effectParam: prm
                            )
                        }
                    }
                }
            }
            cursor = endPos
            patterns.append(pat)
        }

        // Decode instruments (first sample of each instrument into slots 1..31)
        var samples: [Sample] = (1...TrackerModule.maxSamples).map { Sample(id: $0) }
        for instIdx in 0..<numInstruments {
            guard cursor + 29 <= data.count else { break }
            let instHeaderSize = Int(readLE32(data, offset: cursor))
            let instName = readAscii(data, offset: cursor + 4, length: 22)
            let numSamples = Int(readLE16(data, offset: cursor + 27))
            cursor += max(29, instHeaderSize)

            guard numSamples > 0 else {
                samples[instIdx] = Sample(id: instIdx + 1, name: instName)
                continue
            }

            // Read sample headers (40 bytes each)
            struct XMSmpMeta {
                let lenBytes: Int
                let loopStart: Int
                let loopLen: Int
                let vol: UInt8
                let type: UInt8
                let name: String
            }
            var metas: [XMSmpMeta] = []
            for _ in 0..<numSamples {
                guard cursor + 40 <= data.count else { break }
                let len = Int(readLE32(data, offset: cursor))
                let lStart = Int(readLE32(data, offset: cursor + 4))
                let lLen = Int(readLE32(data, offset: cursor + 8))
                let vol = min(64, data[cursor + 12])
                let type = data[cursor + 14]
                let sName = readAscii(data, offset: cursor + 18, length: 22)
                metas.append(XMSmpMeta(lenBytes: len, loopStart: lStart, loopLen: lLen, vol: vol, type: type, name: sName))
                cursor += 40
            }

            // Read sample delta-encoded PCM data
            for (sIdx, meta) in metas.enumerated() {
                let avail = min(meta.lenBytes, max(0, data.count - cursor))
                let is16Bit = (meta.type & 0x10) != 0
                let isLooped = (meta.type & 0x03) != 0

                if sIdx == 0 && avail > 0 {
                    var pcm: [Int8] = []
                    if is16Bit {
                        let count = avail / 2
                        pcm.reserveCapacity(count)
                        var acc: Int16 = 0
                        for i in 0..<count {
                            let delta = Int16(bitPattern: readLE16(data, offset: cursor + i * 2))
                            acc &+= delta
                            pcm.append(Int8(clamping: Int(acc >> 8)))
                        }
                        let ls = isLooped ? (meta.loopStart / 2) : 0
                        let ll = isLooped ? (meta.loopLen / 2) : 0
                        samples[instIdx] = Sample(
                            id: instIdx + 1,
                            name: instName.isEmpty ? meta.name : instName,
                            data: pcm,
                            volume: meta.vol,
                            loopStart: ls,
                            loopLength: ll
                        )
                    } else {
                        pcm.reserveCapacity(avail)
                        var acc: Int8 = 0
                        for i in 0..<avail {
                            let delta = Int8(bitPattern: data[cursor + i])
                            acc &+= delta
                            pcm.append(acc)
                        }
                        samples[instIdx] = Sample(
                            id: instIdx + 1,
                            name: instName.isEmpty ? meta.name : instName,
                            data: pcm,
                            volume: meta.vol,
                            loopStart: isLooped ? meta.loopStart : 0,
                            loopLength: isLooped ? meta.loopLen : 0
                        )
                    }
                }
                cursor += avail
            }
        }

        return TrackerModule(
            title: title.isEmpty ? "Imported XM" : title,
            channelCount: channelCount,
            formatTag: ModFormatTag.defaultTag(channelCount: channelCount, patternCount: patterns.count),
            samples: samples,
            orders: orders,
            restartPosition: min(orders.count - 1, restartPos),
            patterns: patterns,
            initialSpeed: defaultSpeed,
            initialBPM: defaultBPM
        )
    }

    // MARK: - Scream Tracker 3 (.s3m) Importer

    private static func decodeS3M(_ data: Data) throws -> TrackerModule {
        let title = readAscii(data, offset: 0, length: 28)
        let ordNum = Int(readLE16(data, offset: 32))
        let insNum = min(TrackerModule.maxSamples, Int(readLE16(data, offset: 34)))
        let patNum = max(1, min(128, Int(readLE16(data, offset: 36))))
        let signedSamples = readLE16(data, offset: 42) == 1
        let initialSpeed = max(1, min(31, Int(data[49])))
        let initialTempo = max(32, min(255, Int(data[50])))

        // Map active S3M channels (bytes 64..95)
        var channelMap: [Int: Int] = [:]
        var activeCount = 0
        for ch in 0..<32 {
            let setting = data[64 + ch]
            if setting < 16 && activeCount < 16 {
                channelMap[ch] = activeCount
                activeCount += 1
            }
        }
        let channelCount = max(4, min(16, activeCount))

        var cursor = 96
        var orders: [Int] = []
        for i in 0..<ordNum {
            guard cursor + i < data.count else { break }
            let o = Int(data[cursor + i])
            if o < patNum { orders.append(o) }
        }
        if orders.isEmpty { orders = [0] }
        cursor += ordNum

        var instParaPtrs: [Int] = []
        for _ in 0..<insNum {
            guard cursor + 2 <= data.count else { break }
            instParaPtrs.append(Int(readLE16(data, offset: cursor)) * 16)
            cursor += 2
        }

        var patParaPtrs: [Int] = []
        for _ in 0..<patNum {
            guard cursor + 2 <= data.count else { break }
            patParaPtrs.append(Int(readLE16(data, offset: cursor)) * 16)
            cursor += 2
        }

        // Decode samples
        var samples: [Sample] = (1...TrackerModule.maxSamples).map { Sample(id: $0) }
        for (idx, ptr) in instParaPtrs.enumerated() {
            guard ptr + 80 <= data.count, data[ptr] == 1 else { continue }
            let memSegHi = Int(data[ptr + 13])
            let memSegLo = Int(readLE16(data, offset: ptr + 14))
            let dataOffset = ((memSegHi << 16) | memSegLo) * 16
            let length = min(131_070, Int(readLE32(data, offset: ptr + 16)))
            let loopBeg = Int(readLE32(data, offset: ptr + 20))
            let loopEnd = Int(readLE32(data, offset: ptr + 24))
            let vol = min(64, data[ptr + 28])
            let flags = data[ptr + 31]
            let isLooped = (flags & 0x01) != 0
            let name = readAscii(data, offset: ptr + 48, length: 22)

            var pcm: [Int8] = []
            if length > 0 && dataOffset < data.count {
                let avail = min(length, data.count - dataOffset)
                pcm.reserveCapacity(avail)
                for i in 0..<avail {
                    let b = data[dataOffset + i]
                    pcm.append(signedSamples ? Int8(bitPattern: b) : Int8(Int(b) - 128))
                }
            }
            samples[idx] = Sample(
                id: idx + 1,
                name: name,
                data: pcm,
                volume: vol,
                loopStart: isLooped ? loopBeg : 0,
                loopLength: isLooped ? max(0, loopEnd - loopBeg) : 0
            )
        }

        // Decode packed S3M patterns
        var patterns: [Pattern] = []
        for ptr in patParaPtrs {
            var pat = Pattern(channelCount: channelCount, rowCount: 64)
            guard ptr > 0 && ptr + 2 <= data.count else {
                patterns.append(pat)
                continue
            }
            let packedLen = Int(readLE16(data, offset: ptr))
            var p = ptr + 2
            let endPos = min(data.count, ptr + 2 + packedLen)
            var row = 0

            while row < 64 && p < endPos {
                let what = data[p]; p += 1
                if what == 0 {
                    row += 1
                    continue
                }
                let rawCh = Int(what & 0x1F)
                var period: UInt16 = 0
                var inst: UInt8 = 0
                var fx: UInt8 = 0
                var prm: UInt8 = 0

                if (what & 0x20) != 0 && p + 1 < endPos {
                    let note = data[p]
                    inst = data[p + 1]
                    p += 2
                    if note < 0xFE {
                        let oct = Int(note >> 4)
                        let semi = Int(note & 0x0F)
                        let ptIdx = max(0, min(35, (oct - 3) * 12 + semi))
                        period = PeriodTable.period(forNoteIndex: ptIdx)
                    }
                }
                if (what & 0x40) != 0 && p < endPos {
                    let vol = data[p]; p += 1
                    if vol <= 64 {
                        fx = 0xC
                        prm = vol
                    }
                }
                if (what & 0x80) != 0 && p + 1 < endPos {
                    let cmd = data[p]
                    let info = data[p + 1]
                    p += 2
                    // Map core S3M commands (A=Speed, B=Jump, C=Break, D=VolSlide, T=Tempo)
                    switch cmd {
                    case 1: fx = 0xF; prm = min(31, info)     // Axx -> Fxx speed
                    case 2: fx = 0xB; prm = info              // Bxx -> Bxx jump
                    case 3: fx = 0xD; prm = info              // Cxx -> Dxx break
                    case 4: fx = 0xA; prm = info              // Dxx -> Axx vol slide
                    case 7: fx = 0x3; prm = info              // Gxx -> 3xx tone porta
                    case 8: fx = 0x4; prm = info              // Hxx -> 4xx vibrato
                    case 10: fx = 0x0; prm = info             // Jxx -> 0xy arpeggio
                    case 15: fx = 0x9; prm = info             // Oxx -> 9xx offset
                    case 20: fx = 0xF; prm = max(32, info)    // Txx -> Fxx BPM
                    default: break
                    }
                }

                if let dstCh = channelMap[rawCh], dstCh < channelCount {
                    pat[row, dstCh] = PatternCell(period: period, sample: min(31, inst), effect: fx, effectParam: prm)
                }
            }
            patterns.append(pat)
        }

        return TrackerModule(
            title: title.isEmpty ? "Imported S3M" : String(title.prefix(20)),
            channelCount: channelCount,
            formatTag: ModFormatTag.defaultTag(channelCount: channelCount, patternCount: patterns.count),
            samples: samples,
            orders: orders,
            patterns: patterns,
            initialSpeed: initialSpeed,
            initialBPM: initialTempo
        )
    }

    // MARK: - Binary Helpers

    private static func readBE16(_ data: Data, offset: Int) -> UInt16 {
        guard offset + 1 < data.count else { return 0 }
        return (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    private static func readBE32(_ data: Data, offset: Int) -> UInt32 {
        guard offset + 3 < data.count else { return 0 }
        return (UInt32(data[offset]) << 24) |
               (UInt32(data[offset + 1]) << 16) |
               (UInt32(data[offset + 2]) << 8) |
               UInt32(data[offset + 3])
    }

    private static func readLE16(_ data: Data, offset: Int) -> UInt16 {
        guard offset + 1 < data.count else { return 0 }
        return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readLE32(_ data: Data, offset: Int) -> UInt32 {
        guard offset + 3 < data.count else { return 0 }
        return UInt32(data[offset]) |
               (UInt32(data[offset + 1]) << 8) |
               (UInt32(data[offset + 2]) << 16) |
               (UInt32(data[offset + 3]) << 24)
    }

    private static func readAscii(_ data: Data, offset: Int, length: Int) -> String {
        guard offset < data.count else { return "" }
        let end = min(data.count, offset + length)
        var bytes: [UInt8] = []
        for i in offset..<end {
            let b = data[i]
            if b == 0 { break }
            bytes.append((b >= 32 && b <= 126) ? b : 32)
        }
        return (String(bytes: bytes, encoding: .ascii) ?? "").trimmingCharacters(in: .whitespaces)
    }
}
