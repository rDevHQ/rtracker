import Foundation

/// Builds "Midnight Paula", an original four-channel Amiga demo module.
public enum DemoModuleFactory {
    public static func makeDemoModule() -> TrackerModule {
        var samples: [Sample] = (1...TrackerModule.maxSamples).map { Sample(id: $0) }

        // 1..4: Tight 90s Amiga Funk Drum Kit
        samples[0] = makeTightFunkKick(slotId: 1)
        samples[1] = makeCrispRimSnare(slotId: 2)
        samples[2] = AmigaLibraryPreset.closedHat.makeSample(slotId: 3)
        samples[2].name = "Funk Closed Hat"
        samples[2].volume = 38
        samples[3] = AmigaLibraryPreset.openHat.makeSample(slotId: 4)
        samples[3].name = "Funk Open Hat"
        samples[3].volume = 40

        // 5: Loopable Funky Slap / FM Electric Bass (note: index 4 = slot 5 is looped for codec test)
        samples[4] = makeFunkSlapBass(slotId: 5)

        // 6..8: Sampled Jazz/Funk Chords (Em7, Cmaj7, B7) — classic Amiga 1-channel chords!
        samples[5] = makeSampledChord(slotId: 6, name: "FM Rhodes Em7", intervals: [0, 3, 7, 10], bright: 0.7)
        samples[6] = makeSampledChord(slotId: 7, name: "FM Rhodes Maj7", intervals: [0, 4, 7, 11], bright: 0.75)
        samples[7] = makeSampledChord(slotId: 8, name: "FM Rhodes Dom7", intervals: [0, 4, 7, 10], bright: 0.85)

        // 9..11: Melodic voices (soft keys, DX7 bell, and warm brass)
        samples[8] = makeSoftKeyPluck(slotId: 9)
        samples[9] = makeDX7BellPiano(slotId: 10)
        samples[10] = makeWarmBrassLead(slotId: 11)

        // 12..18: Classic Amiga tracker sample-slot credits!
        samples[11].name = "======================"
        samples[12].name = "    MIDNIGHT PAULA    "
        samples[13].name = "  Demo for rTracker   "
        samples[14].name = "Co-written by Codex"
        samples[15].name = "  Tribute to the 90s  "
        samples[16].name = "  Amiga Demo Scene!   "
        samples[17].name = "======================"

        // Match the root of the 64-sample bass and lead cycles in the new stabs.
        let chordRootHz = sr / 64
        samples[18] = makeSampledChord(slotId: 19, name: "Minor 7 Stab", intervals: [0, 3, 7, 10], bright: 0.7, rootHz: chordRootHz)
        samples[19] = makeSampledChord(slotId: 20, name: "Major 7 Stab", intervals: [0, 4, 7, 11], bright: 0.75, rootHz: chordRootHz)
        samples[20] = makeSampledChord(slotId: 21, name: "Dominant 7 Stab", intervals: [0, 4, 7, 10], bright: 0.85, rootHz: chordRootHz)

        let p0 = makePatternIntro()
        let p1 = makePatternFunkGroove()
        let p2 = makePatternThemeA()
        let p3 = makePatternThemeB()
        let p4 = makePatternBridge()
        let p5 = makePatternSolo()
        let p6 = makePatternClimax()

        return TrackerModule(
            title: "Midnight Paula",
            channelCount: 4,
            formatTag: .mk,
            samples: samples,
            orders: [0, 1, 2, 3, 4, 5, 2, 6],
            restartPosition: 1, // Seamlessly loop back to the funk groove
            patterns: [p0, p1, p2, p3, p4, p5, p6],
            initialSpeed: 6,
            initialBPM: 122
        )
    }

    // MARK: - Rich 90s Amiga Sampler-Style Instrument Synthesizers

    private static let sr = 16_574.0

    private static func makeTightFunkKick(slotId: Int) -> Sample {
        let len = 2200
        var pcm = [Int8](repeating: 0, count: len)
        var phase = 0.0
        for i in 0..<len {
            let t = Double(i) / sr
            let freq = 52.0 + 210.0 * exp(-t * 48.0)
            phase += (2.0 * .pi * freq) / sr
            let body = sin(phase) * exp(-t * 17.0)
            let punch = i < 32 ? sin(Double(i) * 1.1) * 0.55 * (1.0 - Double(i) / 32.0) : 0.0
            let val = tanh((body + punch) * 1.45)
            pcm[i] = Int8(clamping: Int(round(val * 124.0)))
        }
        return Sample(id: slotId, name: "Funk Kick", data: pcm, volume: 64)
    }

    private static func makeCrispRimSnare(slotId: Int) -> Sample {
        let len = 2600
        var pcm = [Int8](repeating: 0, count: len)
        var seed: UInt32 = 0x4A2B_8C1F
        var ph1 = 0.0, ph2 = 0.0
        for i in 0..<len {
            let t = Double(i) / sr
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = (Double(seed >> 16) / 32768.0) - 1.0
            let f1 = 195.0 + 110.0 * exp(-t * 50.0)
            ph1 += (2.0 * .pi * f1) / sr
            ph2 += (2.0 * .pi * 340.0) / sr
            let shell = (sin(ph1) * 0.50 + sin(ph2) * 0.25) * exp(-t * 28.0)
            let wires = noise * exp(-t * 17.5) * 0.72
            let val = max(-1.0, min(1.0, (shell + wires) * 1.15))
            pcm[i] = Int8(clamping: Int(round(val * 122.0)))
        }
        return Sample(id: slotId, name: "Tight Funk Snare", data: pcm, volume: 60)
    }

    /// Punchy FM Slap Bass with bright pluck transient + warm looped sustain tail!
    private static func makeFunkSlapBass(slotId: Int) -> Sample {
        // An exact 64-sample cycle gives the bass a repeatable pitch and clean loop.
        let cycle = 64
        let attackLen = 1920 // 30 cycles of bright FM slap attack
        let totalLen = attackLen + cycle * 2 // ends with clean 128-sample loop
        var pcm = [Int8](repeating: 0, count: totalLen)

        for i in 0..<totalLen {
            let t = Double(i) / sr
            let phase = (Double(i) / Double(cycle)) * 2.0 * .pi
            let modEnv = i < attackLen ? (3.8 * exp(-t * 24.0) + 0.35) : 0.35
            let fm = sin(phase + modEnv * sin(phase * 2.0))
            let sub = sin(phase) * 0.45
            let amp = i < attackLen ? (0.72 + 0.28 * exp(-t * 14.0)) : 0.72
            let val = max(-1.0, min(1.0, (fm * 0.65 + sub) * amp))
            pcm[i] = Int8(clamping: Int(round(val * 120.0)))
        }
        return Sample(
            id: slotId,
            name: "FM Slap Bass",
            data: pcm,
            finetune: 0,
            volume: 60,
            loopStart: attackLen,
            loopLength: cycle * 2
        )
    }

    /// Four-note FM Rhodes chord voiced at the requested root frequency.
    private static func makeSampledChord(
        slotId: Int, name: String, intervals: [Int], bright: Double, rootHz: Double = 261.63
    ) -> Sample {
        let len = 5600
        var pcm = [Int8](repeating: 0, count: len)
        let freqs = intervals.map { rootHz * pow(2.0, Double($0) / 12.0) }

        for i in 0..<len {
            let t = Double(i) / sr
            let env = exp(-t * 3.8)
            let tineEnv = exp(-t * 18.0) * bright
            var sum = 0.0
            for f in freqs {
                let p = 2.0 * .pi * f * t
                // Classic DX7 EP: carrier + subtle 2x/7x bell tine on attack
                sum += sin(p + (0.65 * tineEnv + 0.15) * sin(p * 2.0))
                sum += 0.18 * tineEnv * sin(p * 7.0)
            }
            let val = max(-1.0, min(1.0, (sum / Double(freqs.count)) * env * 1.15))
            pcm[i] = Int8(clamping: Int(round(val * 118.0)))
        }
        return Sample(id: slotId, name: name, data: pcm, volume: 48)
    }

    /// One-shot key pluck with the same 64-sample fundamental as the bass.
    private static func makeSoftKeyPluck(slotId: Int) -> Sample {
        let length = 4096
        var pcm = [Int8](repeating: 0, count: length)
        for i in pcm.indices {
            let frame = Double(i)
            let phase = frame * 2.0 * .pi / 64.0
            let attack = min(1.0, frame / 36.0)
            let release = min(1.0, Double(length - 1 - i) / 512.0)
            let body = exp(-frame / 860.0)
            let bite = exp(-frame / 140.0)
            let tone = 0.78 * sin(phase) + 0.14 * sin(2 * phase) + 0.18 * bite * sin(3 * phase)
            pcm[i] = Int8(clamping: Int(round(120 * tone * attack * body * release)))
        }
        return Sample(id: slotId, name: "Soft Key Pluck", data: pcm, volume: 42)
    }

    /// Sparkling DX7 FM Bell / Rhodes pluck for counter-melodies & arps.
    private static func makeDX7BellPiano(slotId: Int) -> Sample {
        let len = 4400
        var pcm = [Int8](repeating: 0, count: len)
        let f = 261.63
        for i in 0..<len {
            let t = Double(i) / sr
            let p = 2.0 * .pi * f * t
            let env = exp(-t * 5.2)
            let mod = 2.6 * exp(-t * 15.0)
            let v = (sin(p + mod * sin(p * 3.0)) * 0.75 + sin(p * 2.0) * 0.25 * exp(-t * 9.0)) * env
            pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, v)) * 118.0)))
        }
        return Sample(id: slotId, name: "DX7 Bell Pluck", data: pcm, volume: 46)
    }

    /// Warm poly-brass lead for harmonic fills and bridge.
    private static func makeWarmBrassLead(slotId: Int) -> Sample {
        let len = 256
        var pcm = [Int8](repeating: 0, count: len)
        for i in 0..<len {
            let p = (Double(i) / 64.0) * 2.0 * .pi
            let slow = (Double(i) / Double(len)) * 2.0 * .pi
            let v = 0.45 * sin(p) + 0.32 * sin(2 * p + slow) + 0.20 * sin(3 * p) + 0.12 * sin(4 * p - slow) + 0.06 * sin(6 * p)
            pcm[i] = Int8(clamping: Int(round(max(-1.0, min(1.0, v)) * 114.0)))
        }
        return Sample(id: slotId, name: "Amiga Poly Brass", data: pcm, volume: 46, loopStart: 0, loopLength: len)
    }

    // MARK: - Note Constants (C-1 = 0, C-2 = 12, C-3 = 24)

    private static func p(_ noteIndex: Int) -> UInt16 {
        PeriodTable.period(forNoteIndex: max(0, min(35, noteIndex)))
    }

    private static let C1 = 0, D1 = 2, Ds1 = 3, E1 = 4, Fs1 = 6, G1 = 7, A1 = 9, B1 = 11
    private static let C2 = 12, Cs2 = 13, D2 = 14, Ds2 = 15, E2 = 16, F2 = 17, Fs2 = 18, G2 = 19, A2 = 21, B2 = 23
    private static let C3 = 24, D3 = 26, Ds3 = 27, E3 = 28, Fs3 = 30, G3 = 31, A3 = 33, B3 = 35

    // MARK: - Funk Rhythm & Harmony Writers

    /// Tight 16th-note Dr. Awesome / Romeo Knight funk beat on Channel 1 (with ghost snares & human hat accents!).
    private static func writeFunkDrums(into pat: inout Pattern, ch: Int, variation: Int, fillAtEnd: Bool) {
        for row in 0..<64 {
            let step = row % 16

            if fillAtEnd && row >= 56 {
                switch row {
                case 56: pat[row, ch] = PatternCell(period: p(C2), sample: 1, effect: 0, effectParam: 0)
                case 57: pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x16) // ghost
                case 58: pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x2C)
                case 59: pat[row, ch] = PatternCell(period: p(C2), sample: 1, effect: 0xC, effectParam: 0x34)
                case 60: pat[row, ch] = PatternCell(period: p(D2), sample: 2, effect: 0xC, effectParam: 0x38)
                case 61: pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x18)
                case 62: pat[row, ch] = PatternCell(period: p(E2), sample: 2, effect: 0xE, effectParam: 0x93) // snare roll
                case 63: pat[row, ch] = PatternCell(period: p(C2), sample: 4, effect: 0xC, effectParam: 0x2A)
                default: break
                }
                continue
            }

            switch step {
            case 0:  pat[row, ch] = PatternCell(period: p(C2), sample: 1, effect: 0, effectParam: 0)
            case 1:  pat[row, ch] = PatternCell(period: p(F2), sample: 3, effect: 0xC, effectParam: 0x12)
            case 2:  pat[row, ch] = PatternCell(period: p(E2), sample: 3, effect: 0xC, effectParam: 0x26)
            case 3:  pat[row, ch] = PatternCell(period: p(C2), sample: 1, effect: 0xC, effectParam: variation > 0 ? 0x32 : 0x24)
            case 4:  pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0, effectParam: 0)
            case 5:  pat[row, ch] = PatternCell(period: p(F2), sample: 3, effect: 0xC, effectParam: 0x10)
            case 6:  pat[row, ch] = PatternCell(period: p(C2), sample: 4, effect: 0xC, effectParam: 0x24) // open hat swing
            case 7:  pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x14) // ghost snare!
            case 8:  pat[row, ch] = PatternCell(period: p(E2), sample: 3, effect: 0xC, effectParam: 0x24)
            case 9:  pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x16) // ghost snare!
            case 10: pat[row, ch] = PatternCell(period: p(C2), sample: 1, effect: 0, effectParam: 0)
            case 11: pat[row, ch] = PatternCell(period: p(F2), sample: 3, effect: 0xC, effectParam: 0x18)
            case 12: pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0, effectParam: 0)
            case 13: pat[row, ch] = PatternCell(period: p(E2), sample: 3, effect: 0xC, effectParam: 0x14)
            case 14: pat[row, ch] = PatternCell(period: p(C2), sample: variation > 0 ? 1 : 4, effect: 0xC, effectParam: variation > 0 ? 0x38 : 0x26)
            case 15: pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x16) // ghost pickup
            default: break
            }
        }
    }

    /// Syncopated 16th-note slap bassline for Em7 -> Cmaj7 -> Am7 -> B7 with octave pops & chromatic walk-ups!
    private static func writeMainFunkBass(into pat: inout Pattern, ch: Int) {
        let notes: [(Int, Int, UInt8, UInt8)] = [
            // Bar 1: Em7 (00..0F)
            (0,  E1,  0xC, 0x3C), (2,  E2,  0xC, 0x2A), (3,  E1,  0xC, 0x36),
            (5,  G1,  0xC, 0x26), (6,  B1,  0xC, 0x38), (8,  D2,  0xC, 0x32),
            (10, E1,  0xC, 0x3C), (12, E2,  0xC, 0x2C), (13, D2,  0xC, 0x24),
            (14, B1,  0xC, 0x34), (15, D2,  0xC, 0x28),
            // Bar 2: Cmaj7 (10..1F)
            (16, C1,  0xC, 0x3C), (18, C2,  0xC, 0x2C), (19, C1,  0xC, 0x36),
            (21, E1,  0xC, 0x28), (22, G1,  0xC, 0x38), (24, B1,  0xC, 0x30),
            (26, C1,  0xC, 0x3C), (28, G1,  0xC, 0x34), (29, A1,  0xC, 0x28),
            (30, B1,  0xC, 0x34), (31, G1,  0xC, 0x26),
            // Bar 3: Am7 (20..2F)
            (32, A1,  0xC, 0x3C), (34, A2,  0xC, 0x2A), (35, A1,  0xC, 0x36),
            (37, G1,  0xC, 0x28), (38, E1,  0xC, 0x36), (40, A1,  0xC, 0x3A),
            (42, C2,  0xC, 0x34), (44, E2,  0xC, 0x32), (45, D2,  0xC, 0x24),
            (46, C2,  0xC, 0x34), (47, A1,  0xC, 0x2C),
            // Bar 4: B7 with chromatic walk-up into E (30..3F)
            (48, B1,  0xC, 0x3C), (50, B2,  0xC, 0x2C), (51, B1,  0xC, 0x36),
            (53, Fs1, 0xC, 0x2A), (54, A1,  0xC, 0x38), (56, B1,  0xC, 0x3A),
            (58, A1,  0xC, 0x32), (60, B1,  0xC, 0x38), (61, C2,  0xC, 0x30),
            (62, Cs2, 0xC, 0x34), (63, D2,  0xC, 0x38)
        ]
        for (r, n, fx, prm) in notes {
            pat[r, ch] = PatternCell(period: p(n), sample: 5, effect: fx, effectParam: prm)
        }
    }

    /// Syncopated FM Rhodes chords (Em7 -> Cmaj7 -> Am7 -> B7) with warm Cxx echoes on Channel 3.
    private static func writeFunkRhodesChords(into pat: inout Pattern, ch: Int, addBells: Bool) {
        let stabs: [(row: Int, note: Int, smp: UInt8, vol: UInt8)] = [
            // Em7
            (0,  E2, 6, 0x30), (3,  E2, 6, 0x18), (6,  E2, 6, 0x2A), (9,  E2, 6, 0x14), (14, E2, 6, 0x24),
            // Cmaj7
            (16, C2, 7, 0x30), (19, C2, 7, 0x18), (22, C2, 7, 0x2A), (25, C2, 7, 0x14), (30, C2, 7, 0x24),
            // Am7
            (32, A1, 6, 0x30), (35, A1, 6, 0x18), (38, A1, 6, 0x2A), (41, A1, 6, 0x14), (46, A1, 6, 0x26),
            // B7
            (48, B1, 8, 0x32), (51, B1, 8, 0x1A), (54, B1, 8, 0x2C), (58, B1, 8, 0x24), (61, B1, 8, 0x14)
        ]
        for s in stabs {
            pat[s.row, ch] = PatternCell(period: p(s.note), sample: s.smp, effect: 0xC, effectParam: s.vol)
        }

        if addBells {
            let sparkles: [(Int, Int)] = [
                (11, B2), (12, E3), (27, G2), (28, B2), (43, E2), (44, A2), (56, Fs3), (62, Ds3)
            ]
            for (r, n) in sparkles {
                if pat[r, ch].period == 0 {
                    pat[r, ch] = PatternCell(period: p(n), sample: 10, effect: 0xC, effectParam: 0x22)
                }
            }
        }
    }

    // MARK: - 7 Song Patterns

    /// PAT 00: Establish the beat and introduce the hook in short phrases.
    private static func makePatternIntro() -> Pattern {
        var pat = makeBackbeatPattern(alternate: false)
        pat[0, 0] = PatternCell(period: p(C2), sample: 1, effect: 0xF, effectParam: 122)
        writeLead(into: &pat, phrase: [
            (21, E3, 35), (24, G2, 28), (27, E3, 33),
            (53, Fs2, 36), (59, B2, 32)
        ])
        return pat
    }

    /// PAT 01: Full Funk Groove — drums + slap bass + Rhodes + warm brass stabs
    private static func makePatternFunkGroove() -> Pattern {
        var pat = Pattern(channelCount: 4, rowCount: 64)
        writeFunkDrums(into: &pat, ch: 0, variation: 0, fillAtEnd: true)
        writeMainFunkBass(into: &pat, ch: 1)
        writeFunkRhodesChords(into: &pat, ch: 2, addBells: true)

        // Warm brass call-and-response phrases
        let brass: [(Int, Int, UInt8, UInt8)] = [
            (0,  E2,  0x4, 0x32), (6,  G2,  0xC, 0x2C), (8,  Fs2, 0x3, 0x12), (12, E2,  0xA, 0x03),
            (16, G2,  0x4, 0x32), (22, B2,  0xC, 0x2E), (24, A2,  0x3, 0x12), (28, G2,  0xA, 0x03),
            (32, E2,  0x4, 0x32), (38, A2,  0xC, 0x30), (40, G2,  0x3, 0x12), (44, E2,  0xA, 0x03),
            (48, Fs2, 0x4, 0x43), (54, A2,  0xC, 0x30), (56, B2,  0x4, 0x43), (60, Ds2, 0xA, 0x03)
        ]
        for (r, n, fx, prm) in brass {
            pat[r, 3] = PatternCell(period: p(n), sample: 11, effect: fx, effectParam: prm)
        }
        return pat
    }

    /// PAT 02: The hook answers the offbeat stabs and leaves the backbeat exposed.
    private static func makePatternThemeA() -> Pattern {
        var pat = makeBackbeatPattern(alternate: false)
        writeLead(into: &pat, phrase: [
            (5, E3, 42), (8, B2, 32), (11, E3, 38),
            (21, E3, 41), (24, B2, 31), (27, G2, 36),
            (37, C3, 41), (40, A2, 31), (43, C3, 37),
            (53, Fs2, 38), (56, Ds2, 30), (59, B2, 34)
        ])
        return pat
    }

    /// PAT 03: A lower-register response before the half-time bridge.
    private static func makePatternThemeB() -> Pattern {
        var pat = makeBackbeatPattern(alternate: true)
        writeLead(into: &pat, phrase: [
            (3, G2, 38), (6, B2, 34), (11, E3, 41),
            (19, G2, 37), (22, B2, 33), (27, C3, 39),
            (35, E2, 37), (38, A2, 33), (43, C3, 39),
            (51, Fs2, 38), (54, A2, 33), (59, Fs2, 34)
        ])
        return pat
    }

    /// PAT 04: Harmonic Bridge (Cmaj7 -> D -> Bm7 -> Em7 -> Am7 -> B7) with DX7 bells & warm brass
    private static func makePatternBridge() -> Pattern {
        var pat = Pattern(channelCount: 4, rowCount: 64)
        // Laid-back half-time groove building into snare roll
        for row in 0..<56 {
            let s = row % 16
            if s == 0 { pat[row, 0] = PatternCell(period: p(C2), sample: 1, effect: 0xC, effectParam: 0x38) }
            else if s == 8 { pat[row, 0] = PatternCell(period: p(C2), sample: 2, effect: 0xC, effectParam: 0x34) }
            else if s % 2 == 0 { pat[row, 0] = PatternCell(period: p(E2), sample: 3, effect: 0xC, effectParam: 0x20) }
        }
        for i in 0..<8 {
            pat[56 + i, 0] = PatternCell(period: p(C2 + i / 2), sample: 2, effect: 0xC, effectParam: UInt8(28 + i * 4))
        }

        // Melodic bridge bassline
        let bNotes: [(Int, Int)] = [
            (0, C1), (6, G1), (8, C2), (14, B1),
            (16, D1), (22, A1), (24, D2), (30, C2),
            (32, B1), (38, Fs1), (40, E1), (46, G1),
            (48, A1), (52, A1), (56, B1), (60, B1), (62, Ds1)
        ]
        for (r, n) in bNotes {
            pat[r, 1] = PatternCell(period: p(n), sample: 5, effect: 0xC, effectParam: 0x3A)
        }

        // Warm Rhodes chords across bridge progression
        let chords: [(Int, Int, UInt8)] = [
            (0, C2, 7), (8, C2, 7), (16, D2, 7), (24, D2, 7),
            (32, B1, 6), (40, E2, 6), (48, A1, 6), (56, B1, 8)
        ]
        for (r, n, smp) in chords {
            pat[r, 2] = PatternCell(period: p(n), sample: smp, effect: 0xC, effectParam: 0x32)
            if r + 3 < 64 { pat[r + 3, 2] = PatternCell(period: p(n), sample: smp, effect: 0xC, effectParam: 0x18) }
        }

        // Sparkling DX7 Bell melody
        let bells: [(Int, Int)] = [
            (0, E3), (3, G3), (6, B3), (10, G3), (12, E3),
            (16, Fs3), (19, A3), (22, Fs3), (26, D3), (28, A2),
            (32, D3), (35, Fs3), (38, B3), (40, G3), (44, E3),
            (48, E3), (50, A3), (52, G3), (56, Fs3), (58, Ds3), (60, B2), (62, Fs3)
        ]
        for (r, n) in bells {
            pat[r, 3] = PatternCell(period: p(n), sample: 10, effect: 0xC, effectParam: 0x2E)
        }
        return pat
    }

    /// PAT 05: Bring the hook back early after the bridge and answer it lower.
    private static func makePatternSolo() -> Pattern {
        var pat = makeBackbeatPattern(alternate: true)
        writeLead(into: &pat, phrase: [
            (1, B2, 39), (5, E3, 42), (8, B2, 30), (11, G2, 36),
            (17, B2, 37), (21, C3, 41), (24, G2, 29), (27, E2, 35),
            (33, A2, 38), (37, C3, 41), (40, A2, 30), (43, E2, 35),
            (49, A2, 37), (53, Fs2, 41), (59, Ds2, 35)
        ])
        return pat
    }

    /// PAT 06: Reprise the hook with a rise in the third bar.
    private static func makePatternClimax() -> Pattern {
        var pat = makeBackbeatPattern(alternate: false)
        writeLead(into: &pat, phrase: [
            (5, E3, 42), (8, B2, 32), (11, E3, 38),
            (21, E3, 41), (24, B2, 31), (27, G2, 36),
            (37, C3, 41), (40, A2, 31), (43, E3, 39),
            (53, Fs2, 38), (56, Ds2, 30), (59, B2, 34)
        ])
        return pat
    }

    /// Four 16-row bars. The kick and bass lock together on the downbeat and
    /// on the syncopated pickup into beat three. Quieter hats fill gaps in the drum lane.
    private static func makeBackbeatPattern(alternate: Bool) -> Pattern {
        var pat = Pattern(channelCount: 4, rowCount: 64)
        let harmony: [(bass: Int, fifth: Int, pickup: Int, chordRoot: Int, chordSample: UInt8)] = [
            (E1, B1, B1, E2, 19), (C1, G1, G1, C2, 20),
            (A1, E2, A1, A1, 19), (B1, Fs2, Ds1, B1, 21)
        ]

        for (bar, chord) in harmony.enumerated() {
            let start = bar * 16
            let kickPickup = alternate && bar.isMultiple(of: 2) ? 6 : 7
            let drums: [(Int, UInt8, UInt8)] = [
                (0, 1, 64), (2, 3, 30), (4, 2, 60), (5, 3, 17),
                (kickPickup, 1, 55), (8, 3, 34), (10, 1, 60), (12, 2, 62),
                (14, 4, 33), (15, 2, 18)
            ]
            for (step, sample, volume) in drums {
                pat[start + step, 0] = PatternCell(period: p(C2), sample: sample, effect: 0xC, effectParam: volume)
            }

            let bass: [(Int, Int, UInt8)] = [
                (0, chord.bass, 56), (3, chord.bass + 12, 38), (kickPickup, chord.bass, 51),
                (10, chord.fifth, 47), (14, chord.pickup, 42)
            ]
            for (step, note, volume) in bass {
                pat[start + step, 1] = PatternCell(period: p(note), sample: 5, effect: 0xC, effectParam: volume)
            }
            for step in [2, 5, 9, 12, 15] {
                pat[start + step, 1] = PatternCell(effect: 0xE, effectParam: 0xC2)
            }

            let stabs: [(Int, UInt8)] = [(2, 40), (6, 27), (11, 37)]
            for (step, volume) in stabs {
                pat[start + step, 2] = PatternCell(
                    period: p(chord.chordRoot), sample: chord.chordSample, effect: 0xC, effectParam: volume
                )
            }
        }
        return pat
    }

    private static func writeLead(into pat: inout Pattern, phrase: [(row: Int, note: Int, volume: UInt8)]) {
        for note in phrase {
            pat[note.row, 3] = PatternCell(period: p(note.note), sample: 9, effect: 0xC, effectParam: note.volume)
        }
    }
}
