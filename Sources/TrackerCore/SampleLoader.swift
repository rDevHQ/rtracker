import Foundation
import AVFoundation

public enum SampleLoaderError: Error, LocalizedError {
    case unreadableFile(String)
    case emptyAudio

    public var errorDescription: String? {
        switch self {
        case .unreadableFile(let msg): return "Could not load sample: \(msg)"
        case .emptyAudio: return "The audio file contains no sample frames."
        }
    }
}

/// Built-in procedural waveforms for quick sound design inside rTracker.
public enum SynthWaveform: String, CaseIterable, Identifiable {
    case sine = "Sine"
    case saw = "Sawtooth"
    case square = "Square"
    case pulse25 = "Pulse 25%"
    case triangle = "Triangle"
    case organ = "Amiga Organ"
    case chordMinor = "Minor Chord"
    case kick = "808 Kick"
    case snare = "Crisp Snare"
    case hihat = "Closed Hat"

    public var id: String { rawValue }
}

/// Loads .wav / .aiff / Amiga IFF 8SVX samples into 8-bit signed PCM, and synthesizes classic tracker waves.
public enum SampleLoader {
    /// Load an audio file (.wav, .aiff, .caf, .m4a, or Amiga IFF 8SVX) and convert to 8-bit signed PCM.
    public static func load(from url: URL, slotId: Int) throws -> Sample {
        let data = try Data(contentsOf: url)
        let baseName = String(url.deletingPathExtension().lastPathComponent.prefix(22))

        // Check for Amiga IFF 8SVX header ("FORM" ... "8SVX")
        if data.count > 12,
           String(bytes: data[0..<4], encoding: .ascii) == "FORM",
           String(bytes: data[8..<12], encoding: .ascii) == "8SVX" {
            return try decodeIFF8SVX(data: data, name: baseName, slotId: slotId)
        }

        // Standard CoreAudio / AVAudioFile (.wav, .aiff, .mp3, .flac, etc.)
        let audioFile = try AVAudioFile(forReading: url)
        let srcFormat = audioFile.processingFormat
        let frameCount = AVAudioFrameCount(audioFile.length)
        guard frameCount > 0 else { throw SampleLoaderError.emptyAudio }

        guard let buffer = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: frameCount) else {
            throw SampleLoaderError.unreadableFile("Failed to allocate PCM buffer.")
        }
        try audioFile.read(into: buffer)

        guard let floatData = buffer.floatChannelData else {
            throw SampleLoaderError.unreadableFile("Unsupported PCM layout.")
        }

        let channels = Int(srcFormat.channelCount)
        let totalFrames = Int(buffer.frameLength)
        // Downsample to ~16574 Hz (C-2 Amiga rate) if sample rate is high, to keep .mod size reasonable
        let targetRate: Double = 16_574.0
        let ratio = max(1.0, srcFormat.sampleRate / targetRate)
        let maxOutFrames = 131_070
        let outFrames = min(maxOutFrames, Int(Double(totalFrames) / ratio))
        guard outFrames > 0 else { throw SampleLoaderError.emptyAudio }

        var pcm = [Int8](repeating: 0, count: outFrames % 2 == 0 ? outFrames : outFrames + 1)
        for i in 0..<outFrames {
            let srcPos = Double(i) * ratio
            let idx = min(totalFrames - 1, Int(srcPos))
            var mono: Float = 0
            for ch in 0..<channels {
                mono += floatData[ch][idx]
            }
            mono /= Float(max(1, channels))
            let clamped = max(-1.0, min(1.0, mono))
            pcm[i] = Int8(clamping: Int(round(clamped * 127.0)))
        }

        return Sample(
            id: slotId,
            name: baseName,
            data: pcm,
            finetune: 0,
            volume: 64,
            loopStart: 0,
            loopLength: 0
        )
    }

    private static func decodeIFF8SVX(data: Data, name: String, slotId: Int) throws -> Sample {
        var cursor = 12
        var oneShotHiSamples = 0
        var repeatHiSamples = 0
        var bodyData: [Int8] = []

        while cursor + 8 <= data.count {
            let chunkID = String(bytes: data[cursor..<(cursor + 4)], encoding: .ascii) ?? ""
            let chunkSize = Int(
                (UInt32(data[cursor + 4]) << 24) |
                (UInt32(data[cursor + 5]) << 16) |
                (UInt32(data[cursor + 6]) << 8) |
                UInt32(data[cursor + 7])
            )
            cursor += 8
            guard cursor + chunkSize <= data.count else { break }

            if chunkID == "VHDR" && chunkSize >= 12 {
                oneShotHiSamples = Int(
                    (UInt32(data[cursor]) << 24) |
                    (UInt32(data[cursor + 1]) << 16) |
                    (UInt32(data[cursor + 2]) << 8) |
                    UInt32(data[cursor + 3])
                )
                repeatHiSamples = Int(
                    (UInt32(data[cursor + 4]) << 24) |
                    (UInt32(data[cursor + 5]) << 16) |
                    (UInt32(data[cursor + 6]) << 8) |
                    UInt32(data[cursor + 7])
                )
            } else if chunkID == "BODY" {
                bodyData.reserveCapacity(chunkSize)
                for i in 0..<chunkSize {
                    bodyData.append(Int8(bitPattern: data[cursor + i]))
                }
            }

            cursor += chunkSize + (chunkSize % 2)
        }

        guard !bodyData.isEmpty else {
            throw SampleLoaderError.unreadableFile("IFF 8SVX has no BODY chunk.")
        }

        let loopStart = repeatHiSamples > 2 ? oneShotHiSamples : 0
        let loopLength = repeatHiSamples > 2 ? repeatHiSamples : 0

        return Sample(
            id: slotId,
            name: name,
            data: bodyData,
            finetune: 0,
            volume: 64,
            loopStart: loopStart,
            loopLength: loopLength
        )
    }

    /// Generate a ready-to-play procedural sample tuned to Amiga C-2 (~16574 Hz, 64-sample single cycle = ~259 Hz = C4).
    public static func generate(waveform: SynthWaveform, slotId: Int) -> Sample {
        switch waveform {
        case .sine:
            return loopedCycle(slotId: slotId, name: "Sine Wave", length: 64) { phase in
                sin(phase * 2.0 * .pi)
            }
        case .saw:
            return loopedCycle(slotId: slotId, name: "Amiga Saw", length: 64) { phase in
                2.0 * phase - 1.0
            }
        case .square:
            return loopedCycle(slotId: slotId, name: "Square Lead", length: 64) { phase in
                phase < 0.5 ? 0.85 : -0.85
            }
        case .pulse25:
            return loopedCycle(slotId: slotId, name: "Pulse 25%", length: 64) { phase in
                phase < 0.25 ? 0.85 : -0.85
            }
        case .triangle:
            return loopedCycle(slotId: slotId, name: "Triangle Bass", length: 64) { phase in
                let t = phase < 0.5 ? (phase * 4.0 - 1.0) : (3.0 - phase * 4.0)
                return t * 0.95
            }
        case .organ:
            return loopedCycle(slotId: slotId, name: "Amiga Organ", length: 128) { phase in
                let p = phase * 2.0 * .pi
                return 0.50 * sin(p) + 0.30 * sin(p * 2.0) + 0.15 * sin(p * 3.0) + 0.08 * sin(p * 4.0)
            }
        case .chordMinor:
            // Classic Amiga tracker sampled minor triad (root + minor 3rd + 5th)
            let length = 4096
            var pcm = [Int8](repeating: 0, count: length)
            let baseFreq = 261.63
            let sampleRate = 16_574.0
            let f1 = baseFreq
            let f2 = baseFreq * pow(2.0, 3.0 / 12.0)
            let f3 = baseFreq * pow(2.0, 7.0 / 12.0)
            for i in 0..<length {
                let t = Double(i) / sampleRate
                let env = exp(-t * 4.5)
                let w1 = sawApprox(t * f1)
                let w2 = sawApprox(t * f2)
                let w3 = sawApprox(t * f3)
                let val = (w1 + w2 + w3) * 0.32 * env
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, val)) * 120.0)))
            }
            return Sample(id: slotId, name: "Minor Chord Stab", data: pcm, finetune: 0, volume: 58)
        case .kick:
            let length = 2600
            var pcm = [Int8](repeating: 0, count: length)
            let sampleRate = 16_574.0
            var phase = 0.0
            for i in 0..<length {
                let t = Double(i) / sampleRate
                let freq = 48.0 + 185.0 * exp(-t * 36.0)
                phase += (2.0 * .pi * freq) / sampleRate
                let env = exp(-t * 14.0)
                let click = i < 40 ? sin(Double(i) * 0.9) * 0.5 : 0.0
                let val = tanh((sin(phase) * env + click) * 1.35)
                pcm[i] = Int8(clamping: Int(round(val * 124.0)))
            }
            return Sample(id: slotId, name: "Punchy Kick", data: pcm, finetune: 0, volume: 64)
        case .snare:
            let length = 2800
            var pcm = [Int8](repeating: 0, count: length)
            let sampleRate = 16_574.0
            var seed: UInt32 = 0x1357_9BDF
            var phase = 0.0
            for i in 0..<length {
                let t = Double(i) / sampleRate
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = (Double(seed >> 16) / 32768.0) - 1.0
                let toneFreq = 180.0 + 90.0 * exp(-t * 40.0)
                phase += (2.0 * .pi * toneFreq) / sampleRate
                let tone = sin(phase) * exp(-t * 24.0) * 0.55
                let snap = noise * exp(-t * 16.0) * 0.75
                let val = max(-1.0, min(1.0, tone + snap))
                pcm[i] = Int8(clamping: Int(round(val * 122.0)))
            }
            return Sample(id: slotId, name: "Crisp Snare", data: pcm, finetune: 0, volume: 60)
        case .hihat:
            let length = 900
            var pcm = [Int8](repeating: 0, count: length)
            let sampleRate = 16_574.0
            var seed: UInt32 = 0xCAFE_BABE
            var prev = 0.0
            for i in 0..<length {
                let t = Double(i) / sampleRate
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let white = (Double(seed >> 16) / 32768.0) - 1.0
                // Simple 1-pole high-pass for metallic sheen
                let hp = white - prev * 0.85
                prev = white
                let env = exp(-t * 58.0)
                let val = max(-1.0, min(1.0, hp * env * 0.75))
                pcm[i] = Int8(clamping: Int(round(val * 115.0)))
            }
            return Sample(id: slotId, name: "Closed HiHat", data: pcm, finetune: 0, volume: 46)
        }
    }

    private static func loopedCycle(slotId: Int, name: String, length: Int, generator: (Double) -> Double) -> Sample {
        var pcm = [Int8](repeating: 0, count: length)
        for i in 0..<length {
            let phase = Double(i) / Double(length)
            let v = max(-1.0, min(1.0, generator(phase)))
            pcm[i] = Int8(clamping: Int(round(v * 118.0)))
        }
        return Sample(
            id: slotId,
            name: name,
            data: pcm,
            finetune: 0,
            volume: 60,
            loopStart: 0,
            loopLength: length
        )
    }

    private static func sawApprox(_ cycles: Double) -> Double {
        let p = (cycles - floor(cycles)) * 2.0 * .pi
        return 0.60 * sin(p) + 0.30 * sin(2 * p) + 0.18 * sin(3 * p) + 0.10 * sin(4 * p)
    }
}
