import Foundation

/// Sample DSP processing & built-in retro Amiga ST-01/ST-02-inspired sample library.
public enum SampleDSP {
    /// Find nearest zero-crossing sample index within ±radius to prevent loop clicks.
    public static func snapToZeroCrossing(data: [Int8], around index: Int, radius: Int = 64) -> Int {
        guard data.count > 2 else { return max(0, min(data.count, index)) }
        let clamped = max(0, min(data.count - 1, index))
        var bestIdx = clamped
        var bestDist = Int.max

        let lo = max(1, clamped - radius)
        let hi = min(data.count - 1, clamped + radius)
        for i in lo...hi {
            let prev = Int(data[i - 1])
            let curr = Int(data[i])
            if (prev <= 0 && curr >= 0) || (prev >= 0 && curr <= 0) {
                let dist = abs(i - clamped)
                if dist < bestDist {
                    bestDist = dist
                    bestIdx = i
                }
            }
        }
        // Align to even boundary (ProTracker word alignment)
        return bestIdx - (bestIdx % 2)
    }

    public static func normalize(_ sample: inout Sample) {
        guard !sample.data.isEmpty else { return }
        let peak = sample.data.reduce(0) { max($0, abs(Int($1))) }
        guard peak > 0 && peak < 126 else { return }
        let scale = 126.0 / Double(peak)
        for i in sample.data.indices {
            sample.data[i] = Int8(clamping: Int(round(Double(sample.data[i]) * scale)))
        }
    }

    public static func boost(_ sample: inout Sample, factor: Double = 1.41) {
        guard !sample.data.isEmpty else { return }
        for i in sample.data.indices {
            let v = Double(sample.data[i]) * factor
            sample.data[i] = Int8(clamping: Int(round(max(-127.0, min(127.0, v)))))
        }
    }

    public static func fadeIn(_ sample: inout Sample, fraction: Double = 0.25) {
        guard sample.data.count > 4 else { return }
        let len = max(2, Int(Double(sample.data.count) * fraction))
        for i in 0..<len {
            let gain = Double(i) / Double(len)
            sample.data[i] = Int8(clamping: Int(round(Double(sample.data[i]) * gain)))
        }
    }

    public static func fadeOut(_ sample: inout Sample, fraction: Double = 0.35) {
        guard sample.data.count > 4 else { return }
        let len = max(2, Int(Double(sample.data.count) * fraction))
        let start = sample.data.count - len
        for i in 0..<len {
            let gain = 1.0 - (Double(i) / Double(len))
            sample.data[start + i] = Int8(clamping: Int(round(Double(sample.data[start + i]) * gain)))
        }
    }

    public static func reverse(_ sample: inout Sample) {
        guard !sample.data.isEmpty else { return }
        sample.data.reverse()
        if sample.isLooped {
            let oldEnd = sample.effectiveLoopEnd
            let newStart = max(0, sample.data.count - oldEnd)
            sample.loopStart = newStart - (newStart % 2)
        }
    }

    public static func trimSilence(_ sample: inout Sample, threshold: Int8 = 3) {
        guard sample.data.count > 8 else { return }
        let t = Int(abs(threshold))
        guard let first = sample.data.firstIndex(where: { abs(Int($0)) > t }),
              let last = sample.data.lastIndex(where: { abs(Int($0)) > t }),
              first < last else { return }

        let alignedFirst = first - (first % 2)
        var slice = Array(sample.data[alignedFirst...last])
        if slice.count % 2 != 0 { slice.append(0) }
        sample.data = slice
        if sample.isLooped {
            sample.loopStart = max(0, min(slice.count - 2, sample.loopStart - alignedFirst))
            sample.loopLength = min(slice.count - sample.loopStart, sample.loopLength)
            if sample.loopLength <= 2 {
                sample.loopStart = 0
                sample.loopLength = 0
            }
        }
    }

    /// Compute breakbeat slice byte offsets (either even grid or transient-detected).
    /// Returns sorted byte offsets within `0..<data.count`.
    public static func detectSliceOffsets(data: [Int8], sliceCount: Int, transientBased: Bool) -> [Int] {
        let count = max(2, min(16, sliceCount))
        guard data.count >= count * 4 else { return [0] }

        if !transientBased {
            let step = data.count / count
            return (0..<count).map { i in
                let raw = i * step
                return raw - (raw % 2)
            }
        }

        // Transient energy detection in 128-sample windows
        let windowSize = max(64, min(256, data.count / (count * 4)))
        let numWindows = max(1, data.count / windowSize)
        var energies = [Double](repeating: 0, count: numWindows)
        for w in 0..<numWindows {
            let start = w * windowSize
            let end = min(data.count, start + windowSize)
            var sum = 0.0
            for i in start..<end {
                let v = Double(data[i])
                sum += v * v
            }
            energies[w] = sqrt(sum / Double(max(1, end - start)))
        }

        // Compute positive onset flux
        var flux: [(offset: Int, score: Double)] = []
        for w in 1..<numWindows {
            let diff = energies[w] - energies[w - 1]
            if diff > 4.0 {
                flux.append((w * windowSize, diff))
            }
        }
        flux.sort { $0.score > $1.score }

        let minSpacing = max(256, data.count / (count * 2))
        var chosen: [Int] = [0]
        for cand in flux {
            if chosen.count >= count { break }
            if chosen.allSatisfy({ abs($0 - cand.offset) >= minSpacing }) {
                chosen.append(cand.offset - (cand.offset % 2))
            }
        }

        // Fill any remaining slices evenly if fewer transients were found
        if chosen.count < count {
            let step = data.count / count
            for i in 1..<count where chosen.count < count {
                let pos = (i * step) - ((i * step) % 2)
                if chosen.allSatisfy({ abs($0 - pos) >= minSpacing / 2 }) {
                    chosen.append(pos)
                }
            }
        }
        return chosen.sorted()
    }
}

/// Built-in classic Amiga ST-01/ST-02-inspired retro sample library.
public enum AmigaLibraryPreset: String, CaseIterable, Identifiable {
    case amigaKick = "ST-01 Amiga Kick"
    case subKick808 = "808 Sub Kick"
    case gatedSnare = "Gated Amiga Snare"
    case crispSnare = "Crisp Electro Snare"
    case retroClap = "909 Hand Clap"
    case closedHat = "Closed HiHat"
    case openHat = "Open HiHat"
    case acidBass = "Acid Saw Bass"
    case subBass = "Deep Sub Bass"
    case fmSlapBass = "FM Slap Bass"
    case minorStab = "Rave Minor Stab"
    case majorStab = "House Major Stab"
    case chipPulse25 = "Chip Pulse 25%"
    case chipSquare = "Chip Square Lead"
    case amigaOrgan = "Amiga Organ"
    case warmPad = "Looped Warm Pad"

    public var id: String { rawValue }

    public var category: String {
        switch self {
        case .amigaKick, .subKick808, .gatedSnare, .crispSnare, .retroClap, .closedHat, .openHat:
            return "Drums"
        case .acidBass, .subBass, .fmSlapBass:
            return "Bass"
        case .minorStab, .majorStab:
            return "Chords & Stabs"
        case .chipPulse25, .chipSquare, .amigaOrgan, .warmPad:
            return "Leads & Pads"
        }
    }

    public func makeSample(slotId: Int) -> Sample {
        let sr = 16_574.0
        switch self {
        case .amigaKick:
            return SampleLoader.generate(waveform: .kick, slotId: slotId)
        case .subKick808:
            let len = 4800
            var pcm = [Int8](repeating: 0, count: len)
            var phase = 0.0
            for i in 0..<len {
                let t = Double(i) / sr
                let freq = 42.0 + 140.0 * exp(-t * 28.0)
                phase += (2.0 * .pi * freq) / sr
                let env = exp(-t * 6.0)
                let v = tanh(sin(phase) * env * 1.5)
                pcm[i] = Int8(clamping: Int(round(v * 124.0)))
            }
            return Sample(id: slotId, name: "808 Sub Kick", data: pcm, volume: 64)
        case .gatedSnare:
            let len = 4200
            var pcm = [Int8](repeating: 0, count: len)
            var seed: UInt32 = 0x9876_5432
            var phase = 0.0
            for i in 0..<len {
                let t = Double(i) / sr
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let noise = (Double(seed >> 16) / 32768.0) - 1.0
                let freq = 195.0 + 110.0 * exp(-t * 35.0)
                phase += (2.0 * .pi * freq) / sr
                let gate = i < 3400 ? 1.0 : max(0.0, 1.0 - Double(i - 3400) / 800.0)
                let v = (sin(phase) * exp(-t * 18.0) * 0.55 + noise * exp(-t * 6.5) * 0.72) * gate
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, v)) * 122.0)))
            }
            return Sample(id: slotId, name: "Gated Snare", data: pcm, volume: 62)
        case .crispSnare:
            return SampleLoader.generate(waveform: .snare, slotId: slotId)
        case .retroClap:
            let len = 3200
            var pcm = [Int8](repeating: 0, count: len)
            var seed: UInt32 = 0x55AA_1234
            var lp = 0.0
            for i in 0..<len {
                let t = Double(i) / sr
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let white = (Double(seed >> 16) / 32768.0) - 1.0
                lp += 0.35 * (white - lp)
                let bp = white - lp * 0.6
                let burst: Double
                if i < 180 { burst = 1.0 }
                else if i >= 220 && i < 380 { burst = 0.9 }
                else if i >= 430 && i < 600 { burst = 0.95 }
                else if i >= 620 { burst = exp(-(t - 0.037) * 18.0) * 0.85 }
                else { burst = 0.1 }
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, bp * burst)) * 120.0)))
            }
            return Sample(id: slotId, name: "909 Hand Clap", data: pcm, volume: 58)
        case .closedHat:
            return SampleLoader.generate(waveform: .hihat, slotId: slotId)
        case .openHat:
            let len = 4600
            var pcm = [Int8](repeating: 0, count: len)
            var seed: UInt32 = 0xDEAD_BEEF
            var prev = 0.0
            for i in 0..<len {
                let t = Double(i) / sr
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let white = (Double(seed >> 16) / 32768.0) - 1.0
                let hp = white - prev * 0.88
                prev = white
                let v = hp * exp(-t * 9.5) * 0.72
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, v)) * 116.0)))
            }
            return Sample(id: slotId, name: "Open HiHat", data: pcm, volume: 48)
        case .acidBass:
            let len = 128
            var pcm = [Int8](repeating: 0, count: len)
            for i in 0..<len {
                let p = Double(i) / Double(len)
                let saw = 2.0 * p - 1.0
                let res = sin(p * 2.0 * .pi * 5.0) * 0.35
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, saw * 0.7 + res)) * 120.0)))
            }
            return Sample(id: slotId, name: "Acid Saw Bass", data: pcm, volume: 60, loopStart: 0, loopLength: len)
        case .subBass:
            return SampleLoader.generate(waveform: .triangle, slotId: slotId)
        case .fmSlapBass:
            let len = 3400
            var pcm = [Int8](repeating: 0, count: len)
            let f = 261.63
            for i in 0..<len {
                let t = Double(i) / sr
                let modIdx = 4.2 * exp(-t * 16.0) + 0.5
                let v = sin(2.0 * .pi * f * t + modIdx * sin(2.0 * .pi * f * 2.0 * t)) * exp(-t * 5.5)
                pcm[i] = Int8(clamping: Int(round(v * 120.0)))
            }
            return Sample(id: slotId, name: "FM Slap Bass", data: pcm, volume: 62)
        case .minorStab:
            return SampleLoader.generate(waveform: .chordMinor, slotId: slotId)
        case .majorStab:
            let len = 4096
            var pcm = [Int8](repeating: 0, count: len)
            let f1 = 261.63
            let f2 = f1 * pow(2.0, 4.0 / 12.0)
            let f3 = f1 * pow(2.0, 7.0 / 12.0)
            for i in 0..<len {
                let t = Double(i) / sr
                let env = exp(-t * 4.2)
                let v = (sin(2 * .pi * f1 * t) + sin(2 * .pi * f2 * t) + sin(2 * .pi * f3 * t)
                         + 0.4 * sin(4 * .pi * f1 * t) + 0.4 * sin(4 * .pi * f2 * t)) * 0.25 * env
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, v)) * 120.0)))
            }
            return Sample(id: slotId, name: "House Major Stab", data: pcm, volume: 58)
        case .chipPulse25:
            return SampleLoader.generate(waveform: .pulse25, slotId: slotId)
        case .chipSquare:
            return SampleLoader.generate(waveform: .square, slotId: slotId)
        case .amigaOrgan:
            return SampleLoader.generate(waveform: .organ, slotId: slotId)
        case .warmPad:
            let len = 256
            var pcm = [Int8](repeating: 0, count: len)
            for i in 0..<len {
                let p = Double(i) / Double(len) * 2.0 * .pi
                let v = 0.50 * sin(p) + 0.28 * sin(p * 2.0 + 0.4) + 0.16 * sin(p * 3.0 + 1.1) + 0.08 * sin(p * 5.0)
                pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, v)) * 116.0)))
            }
            return Sample(id: slotId, name: "Looped Warm Pad", data: pcm, volume: 50, loopStart: 0, loopLength: len)
        }
    }
}
