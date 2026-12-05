import Foundation

/// Builds a ready-to-play 4-channel Amiga demo .mod ("Paula Dreams") using classic tracker techniques
/// (single-channel interleaved drums, rolling bassline, 0xy arpeggios, chord stabs & echo tricks).
public enum DemoModuleFactory {
    public static func makeDemoModule() -> TrackerModule {
        var samples: [Sample] = (1...TrackerModule.maxSamples).map { Sample(id: $0) }
        samples[0] = SampleLoader.generate(waveform: .kick, slotId: 1)
        samples[1] = SampleLoader.generate(waveform: .snare, slotId: 2)
        samples[2] = SampleLoader.generate(waveform: .hihat, slotId: 3)
        samples[3] = SampleLoader.generate(waveform: .saw, slotId: 4)
        samples[3].name = "Bass Saw"
        samples[3].volume = 56
        samples[4] = SampleLoader.generate(waveform: .pulse25, slotId: 5)
        samples[4].name = "Chip Arp 25%"
        samples[4].volume = 46
        samples[5] = SampleLoader.generate(waveform: .chordMinor, slotId: 6)
        samples[5].name = "Amiga Stab"
        samples[5].volume = 50
        samples[6] = SampleLoader.generate(waveform: .organ, slotId: 7)
        samples[6].name = "Warm Lead"
        samples[6].volume = 48

        let p0 = makePatternIntro(includeLead: false)
        let p1 = makePatternMain(variation: 0)
        let p2 = makePatternMain(variation: 1)

        return TrackerModule(
            title: "Paula Dreams",
            channelCount: 4,
            formatTag: .mk,
            samples: samples,
            orders: [0, 1, 2, 1],
            restartPosition: 0,
            patterns: [p0, p1, p2],
            initialSpeed: 6,
            initialBPM: 128
        )
    }

    // Helper: note index (C-1 = 0, C-2 = 12, C-3 = 24)
    private static func p(_ noteIndex: Int) -> UInt16 {
        PeriodTable.period(forNoteIndex: noteIndex)
    }

    // Note constants (A-1 = 9, C-2 = 12, D-2 = 14, E-2 = 16, F-2 = 17, G-2 = 19, A-2 = 21, B-2 = 23, C-3 = 24)
    private static let A1 = 9, B1 = 11, C2 = 12, D2 = 14, E2 = 16, F2 = 17, G2 = 19, A2 = 21, B2 = 23
    private static let C3 = 24, D3 = 26, E3 = 28, F3 = 29, G3 = 31

    private static func writeDrums(into pat: inout Pattern, ch: Int, fillAtEnd: Bool) {
        for row in 0..<64 {
            let step = row % 16
            if fillAtEnd && row >= 56 {
                if row % 2 == 0 {
                    pat[row, ch] = PatternCell(period: p(C2 + (row - 56) / 2), sample: 2, effect: 0xC, effectParam: UInt8(36 + (row - 56) * 3))
                }
                continue
            }
            switch step {
            case 0, 10:
                pat[row, ch] = PatternCell(period: p(C2), sample: 1, effect: 0, effectParam: 0)
            case 4, 12:
                pat[row, ch] = PatternCell(period: p(C2), sample: 2, effect: 0, effectParam: 0)
            case 2, 6, 8, 14:
                pat[row, ch] = PatternCell(period: p(E2), sample: 3, effect: 0xC, effectParam: 0x26)
            case 15:
                pat[row, ch] = PatternCell(period: p(G2), sample: 3, effect: 0xC, effectParam: 0x18)
            default:
                break
            }
        }
    }

    private static func writeBass(into pat: inout Pattern, ch: Int) {
        // Progression: Am (0..15), F (16..31), C (32..47), G (48..63)
        let roots = [A1, F2 - 12, C2, G2 - 12]
        for bar in 0..<4 {
            let root = roots[bar]
            let oct = root + 12
            let baseRow = bar * 16
            let pattern: [(Int, Int, UInt8)] = [
                (0, root, 0x38), (2, oct, 0x28), (3, root, 0x32),
                (4, root, 0x38), (6, oct, 0x2A), (8, root, 0x38),
                (10, oct, 0x2C), (11, root, 0x30), (12, root, 0x38),
                (14, oct, 0x28), (15, oct - 2, 0x24)
            ]
            for (offset, note, vol) in pattern {
                pat[baseRow + offset, ch] = PatternCell(period: p(note), sample: 4, effect: 0xC, effectParam: vol)
            }
        }
    }

    private static func writeArp(into pat: inout Pattern, ch: Int) {
        // Classic Amiga 0xy chiptune arpeggios!
        let chords: [(Int, UInt8)] = [
            (A2, 0x37), // Am: 0, +3, +7
            (F2, 0x47), // F:  0, +4, +7
            (C2, 0x47), // C:  0, +4, +7
            (G2, 0x47)  // G:  0, +4, +7
        ]
        for bar in 0..<4 {
            let (root, arp) = chords[bar]
            let base = bar * 16
            for step in stride(from: 0, to: 16, by: 2) {
                let isAccent = step % 4 == 0
                pat[base + step, ch] = PatternCell(
                    period: p(root),
                    sample: 5,
                    effect: 0x0,
                    effectParam: arp
                )
                if !isAccent {
                    pat[base + step + 1, ch] = PatternCell(period: 0, sample: 0, effect: 0xA, effectParam: 0x04)
                }
            }
        }
    }

    private static func makePatternIntro(includeLead: Bool) -> Pattern {
        var pat = Pattern(channelCount: 4, rowCount: 64)
        // Set tempo 128 BPM on row 0
        pat[0, 3] = PatternCell(period: p(A2), sample: 6, effect: 0xF, effectParam: 128)
        writeDrums(into: &pat, ch: 0, fillAtEnd: true)
        writeBass(into: &pat, ch: 1)
        writeArp(into: &pat, ch: 2)

        // Chord stabs with classic Amiga volume echo on channel 4
        let stabRows: [(Int, Int)] = [(0, A2), (6, A2), (16, F2), (22, F2), (32, C2), (38, C2), (48, G2), (54, G2)]
        for (row, note) in stabRows {
            if row > 0 {
                pat[row, 3] = PatternCell(period: p(note), sample: 6, effect: 0xC, effectParam: 0x32)
            }
            if row + 3 < 64 {
                pat[row + 3, 3] = PatternCell(period: p(note), sample: 6, effect: 0xC, effectParam: 0x16)
            }
        }
        return pat
    }

    private static func makePatternMain(variation: Int) -> Pattern {
        var pat = Pattern(channelCount: 4, rowCount: 64)
        writeDrums(into: &pat, ch: 0, fillAtEnd: variation == 1)
        writeBass(into: &pat, ch: 1)
        writeArp(into: &pat, ch: 2)

        // Melodic lead with vibrato (442) and volume slide decay (A02)
        let melodyA: [(Int, Int, UInt8, UInt8)] = [
            (0,  E3, 0x4, 0x42),
            (6,  D3, 0x0, 0x00),
            (8,  C3, 0x4, 0x42),
            (12, B2, 0xA, 0x02),
            (16, A2, 0x4, 0x42),
            (22, C3, 0x0, 0x00),
            (24, F3, 0x4, 0x43),
            (28, E3, 0xA, 0x02),
            (32, E3, 0x4, 0x42),
            (38, G3, 0x0, 0x00),
            (40, E3, 0x4, 0x42),
            (44, C3, 0xA, 0x02),
            (48, D3, 0x4, 0x43),
            (54, B2, 0x0, 0x00),
            (56, G2, 0x4, 0x42),
            (60, B2, 0xA, 0x02)
        ]

        let melodyB: [(Int, Int, UInt8, UInt8)] = [
            (0,  A2, 0x4, 0x42),
            (4,  C3, 0x0, 0x00),
            (6,  E3, 0x0, 0x00),
            (8,  G3, 0x4, 0x43),
            (12, E3, 0xA, 0x02),
            (16, F3, 0x4, 0x42),
            (20, E3, 0x0, 0x00),
            (22, C3, 0x0, 0x00),
            (24, A2, 0x4, 0x42),
            (32, C3, 0x4, 0x42),
            (36, E3, 0x0, 0x00),
            (40, G3, 0x4, 0x43),
            (44, E3, 0x0, 0x00),
            (48, D3, 0x4, 0x42),
            (52, E3, 0x0, 0x00),
            (56, D3, 0x4, 0x53),
            (60, B2, 0xA, 0x03)
        ]

        let phrase = variation == 0 ? melodyA : melodyB
        for (row, note, fx, param) in phrase {
            pat[row, 3] = PatternCell(period: p(note), sample: 7, effect: fx, effectParam: param)
        }
        return pat
    }
}
