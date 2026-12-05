import Foundation

public enum AudioExportError: Error, LocalizedError {
    case emptyModule
    case failedToWrite(String)

    public var errorDescription: String? {
        switch self {
        case .emptyModule: return "Cannot export an empty module."
        case .failedToWrite(let msg): return "WAV export failed: \(msg)"
        }
    }
}

/// Offline stereo WAV and per-channel stem exporter using TrackerEngine's Paula renderer.
public enum AudioExporter {
    /// Render the full song once through its order list to a standard 16-bit stereo PCM WAV file.
    public static func exportStereoWAV(
        module: TrackerModule,
        to url: URL,
        sampleRate: Double = 44_100.0,
        stereoSeparation: Float = 0.72,
        ledFilter: Bool = false,
        linearInterpolation: Bool = true,
        soloChannel: Int? = nil,
        maxSeconds: Double = 600.0
    ) throws {
        guard !module.orders.isEmpty && !module.patterns.isEmpty else {
            throw AudioExportError.emptyModule
        }

        let engine = TrackerEngine(module: module)
        engine.setStereoSeparation(stereoSeparation)
        engine.setLEDFilter(ledFilter)
        engine.setLinearInterpolation(linearInterpolation)
        if let solo = soloChannel {
            engine.setSoloChannels([solo])
        }
        engine.play(fromOrder: 0, patternOnly: false)

        let chunkFrames = 2048
        let maxFrames = Int(maxSeconds * sampleRate)
        var allLeft: [Float] = []
        var allRight: [Float] = []

        var visitedOrders: Set<Int> = []
        var lastOrder = -1
        var totalFrames = 0

        while totalFrames < maxFrames {
            let (l, r) = engine.renderOffline(frameCount: chunkFrames, sampleRate: sampleRate)
            allLeft.append(contentsOf: l)
            allRight.append(contentsOf: r)
            totalFrames += chunkFrames

            let telemetry = engine.snapshotTelemetry()
            if telemetry.orderIndex != lastOrder {
                if lastOrder != -1 {
                    visitedOrders.insert(lastOrder)
                }
                // Stop once playback wraps back to an already-played order
                if visitedOrders.contains(telemetry.orderIndex) && totalFrames > Int(sampleRate * 0.5) {
                    break
                }
                lastOrder = telemetry.orderIndex
            }
        }

        // Add 0.4s tail so final note decays cleanly
        let tailFrames = Int(sampleRate * 0.4)
        engine.stop()
        let (tl, tr) = engine.renderOffline(frameCount: tailFrames, sampleRate: sampleRate)
        allLeft.append(contentsOf: tl)
        allRight.append(contentsOf: tr)

        let wavData = encodeWAV16Stereo(left: allLeft, right: allRight, sampleRate: UInt32(sampleRate))
        do {
            try wavData.write(to: url)
        } catch {
            throw AudioExportError.failedToWrite(error.localizedDescription)
        }
    }

    /// Export one stereo WAV stem per channel into a target directory.
    public static func exportChannelStems(
        module: TrackerModule,
        toDirectory directoryURL: URL,
        sampleRate: Double = 44_100.0,
        stereoSeparation: Float = 0.72,
        ledFilter: Bool = false,
        linearInterpolation: Bool = true
    ) throws -> [URL] {
        let baseName = module.title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        let prefix = baseName.isEmpty ? "Untitled" : baseName

        var urls: [URL] = []
        for ch in 0..<module.channelCount {
            let fileURL = directoryURL.appendingPathComponent(String(format: "%@_CH%02d.wav", prefix, ch + 1))
            try exportStereoWAV(
                module: module,
                to: fileURL,
                sampleRate: sampleRate,
                stereoSeparation: stereoSeparation,
                ledFilter: ledFilter,
                linearInterpolation: linearInterpolation,
                soloChannel: ch
            )
            urls.append(fileURL)
        }
        return urls
    }

    /// Encode float stereo buffers (-1..+1) into a standard RIFF WAVE 16-bit signed PCM file.
    public static func encodeWAV16Stereo(left: [Float], right: [Float], sampleRate: UInt32) -> Data {
        let frameCount = min(left.count, right.count)
        let dataSize = UInt32(frameCount * 4) // 2 channels * 2 bytes
        let riffSize = UInt32(36) + dataSize

        var data = Data(capacity: Int(44 + dataSize))
        data.append(contentsOf: "RIFF".utf8)
        appendLE32(&data, riffSize)
        data.append(contentsOf: "WAVE".utf8)

        // fmt chunk
        data.append(contentsOf: "fmt ".utf8)
        appendLE32(&data, 16)              // PCM chunk size
        appendLE16(&data, 1)               // AudioFormat = PCM
        appendLE16(&data, 2)               // NumChannels = 2
        appendLE32(&data, sampleRate)      // SampleRate
        appendLE32(&data, sampleRate * 4)  // ByteRate
        appendLE16(&data, 4)               // BlockAlign
        appendLE16(&data, 16)              // BitsPerSample

        // data chunk
        data.append(contentsOf: "data".utf8)
        appendLE32(&data, dataSize)

        for i in 0..<frameCount {
            let l = Int16(clamping: Int(round(max(-1.0, min(1.0, left[i])) * 32767.0)))
            let r = Int16(clamping: Int(round(max(-1.0, min(1.0, right[i])) * 32767.0)))
            appendLE16(&data, UInt16(bitPattern: l))
            appendLE16(&data, UInt16(bitPattern: r))
        }
        return data
    }

    /// Export a single 8-bit tracker sample slot to a standard 16-bit mono WAV file (16,574 Hz Amiga C-2 rate).
    public static func exportSampleWAV(sample: Sample, to url: URL, sampleRate: UInt32 = 16_574) throws {
        guard !sample.isEmpty else { throw AudioExportError.emptyModule }
        let frameCount = sample.data.count
        let dataSize = UInt32(frameCount * 2) // 1 channel * 2 bytes
        let riffSize = UInt32(36) + dataSize

        var data = Data(capacity: Int(44 + dataSize))
        data.append(contentsOf: "RIFF".utf8)
        appendLE32(&data, riffSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE32(&data, 16)
        appendLE16(&data, 1)              // PCM
        appendLE16(&data, 1)              // Mono
        appendLE32(&data, sampleRate)
        appendLE32(&data, sampleRate * 2)
        appendLE16(&data, 2)
        appendLE16(&data, 16)
        data.append(contentsOf: "data".utf8)
        appendLE32(&data, dataSize)

        for b in sample.data {
            let s16 = Int16(b) << 8
            appendLE16(&data, UInt16(bitPattern: s16))
        }
        do {
            try data.write(to: url)
        } catch {
            throw AudioExportError.failedToWrite(error.localizedDescription)
        }
    }

    private static func appendLE16(_ data: inout Data, _ v: UInt16) {
        data.append(UInt8(v & 0xFF))
        data.append(UInt8((v >> 8) & 0xFF))
    }

    private static func appendLE32(_ data: inout Data, _ v: UInt32) {
        data.append(UInt8(v & 0xFF))
        data.append(UInt8((v >> 8) & 0xFF))
        data.append(UInt8((v >> 16) & 0xFF))
        data.append(UInt8((v >> 24) & 0xFF))
    }
}
