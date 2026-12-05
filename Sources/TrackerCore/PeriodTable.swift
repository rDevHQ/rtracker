import Foundation

/// Authentic Amiga ProTracker / NoiseTracker period table & pitch utilities.
/// Standard ProTracker covers 3 octaves: C-1 (index 0, period 856) through B-3 (index 35, period 113),
/// with 16 finetune tables (0..7 = 0..+7, 8..15 = -8..-1 in 4-bit two's complement).
public enum PeriodTable {
    /// Amiga PAL Paula master clock (Hz). Sample playback rate = (palClock / 2) / period.
    public static let palClock: Double = 7_093_789.2
    public static let palHalfClock: Double = palClock / 2.0

    public static let noteNames: [String] = [
        "C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"
    ]

    /// Standard 16 finetune tables x 36 notes (C-1..B-3) from ProTracker 2.3D.
    /// Finetune index 0..7 = 0..+7, 8..15 = -8..-1.
    public static let periods: [[UInt16]] = [
        // Finetune 0
        [856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
         428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
         214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113],
        // Finetune +1
        [850, 802, 757, 715, 674, 637, 601, 567, 535, 505, 477, 450,
         425, 401, 379, 357, 337, 318, 300, 284, 268, 253, 239, 225,
         213, 201, 189, 179, 169, 159, 150, 142, 134, 126, 119, 113],
        // Finetune +2
        [844, 796, 752, 709, 670, 632, 597, 563, 532, 502, 474, 447,
         422, 398, 376, 355, 335, 316, 298, 282, 266, 251, 237, 224,
         211, 199, 188, 177, 167, 158, 149, 141, 133, 125, 118, 112],
        // Finetune +3
        [838, 791, 746, 704, 665, 628, 592, 559, 528, 498, 470, 444,
         419, 395, 373, 352, 332, 314, 296, 280, 264, 249, 235, 222,
         209, 198, 187, 176, 166, 157, 148, 140, 132, 125, 118, 111],
        // Finetune +4
        [832, 785, 741, 699, 660, 623, 588, 555, 524, 495, 467, 441,
         416, 392, 370, 350, 330, 312, 294, 278, 262, 247, 233, 220,
         208, 196, 185, 175, 165, 156, 147, 139, 131, 124, 117, 110],
        // Finetune +5
        [826, 779, 736, 694, 655, 619, 584, 551, 520, 491, 463, 437,
         413, 390, 368, 347, 328, 309, 292, 276, 260, 245, 232, 219,
         206, 195, 184, 174, 164, 155, 146, 138, 130, 123, 116, 109],
        // Finetune +6
        [820, 774, 730, 689, 651, 614, 580, 547, 516, 487, 460, 434,
         410, 387, 365, 345, 325, 307, 290, 274, 258, 244, 230, 217,
         205, 193, 183, 172, 163, 154, 145, 137, 129, 122, 115, 109],
        // Finetune +7
        [814, 768, 725, 684, 646, 610, 575, 543, 513, 484, 457, 431,
         407, 384, 363, 342, 323, 305, 288, 272, 256, 242, 228, 216,
         204, 192, 181, 171, 161, 152, 144, 136, 128, 121, 114, 108],
        // Finetune -8
        [907, 856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480,
         453, 428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240,
         226, 214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120],
        // Finetune -7
        [900, 850, 802, 757, 715, 675, 636, 601, 567, 535, 505, 477,
         450, 425, 401, 379, 357, 337, 318, 300, 284, 268, 253, 238,
         225, 212, 200, 189, 179, 169, 159, 150, 142, 134, 126, 119],
        // Finetune -6
        [894, 844, 796, 752, 709, 670, 632, 597, 563, 532, 502, 474,
         447, 422, 398, 376, 355, 335, 316, 298, 282, 266, 251, 237,
         223, 211, 199, 188, 177, 167, 158, 149, 141, 133, 125, 118],
        // Finetune -5
        [887, 838, 791, 746, 704, 665, 628, 592, 559, 528, 498, 470,
         444, 419, 395, 373, 352, 332, 314, 296, 280, 264, 249, 235,
         222, 209, 198, 187, 176, 166, 157, 148, 140, 132, 125, 118],
        // Finetune -4
        [881, 832, 785, 741, 699, 660, 623, 588, 555, 524, 494, 467,
         441, 416, 392, 370, 350, 330, 312, 294, 278, 262, 247, 233,
         220, 208, 196, 185, 175, 165, 156, 147, 139, 131, 123, 117],
        // Finetune -3
        [875, 826, 779, 736, 694, 655, 619, 584, 551, 520, 491, 463,
         437, 413, 390, 368, 347, 328, 309, 292, 276, 260, 245, 232,
         219, 206, 195, 184, 174, 164, 155, 146, 138, 130, 123, 116],
        // Finetune -2
        [868, 820, 774, 730, 689, 651, 614, 580, 547, 516, 487, 460,
         434, 410, 387, 365, 345, 325, 307, 290, 274, 258, 244, 230,
         217, 205, 193, 183, 172, 163, 154, 145, 137, 129, 122, 115],
        // Finetune -1
        [862, 814, 768, 725, 684, 646, 610, 575, 543, 513, 484, 457,
         431, 407, 384, 363, 342, 323, 305, 288, 272, 256, 242, 228,
         216, 203, 192, 181, 171, 161, 152, 144, 136, 128, 121, 114]
    ]

    /// Convert signed finetune (-8..+7) to ProTracker 4-bit table index (0..15).
    public static func finetuneIndex(from signedFinetune: Int8) -> Int {
        let clamped = max(-8, min(7, Int(signedFinetune)))
        return clamped < 0 ? (clamped + 16) : clamped
    }

    /// Convert raw 4-bit ProTracker finetune nibble (0..15) to signed (-8..+7).
    public static func signedFinetune(from nibble: UInt8) -> Int8 {
        let v = Int(nibble & 0x0F)
        return Int8(v >= 8 ? v - 16 : v)
    }

    /// Lookup period for a note index (0 = C-1, 35 = B-3; extended octaves supported via bit-shifts).
    public static func period(forNoteIndex noteIndex: Int, finetune: Int8 = 0) -> UInt16 {
        let ft = finetuneIndex(from: finetune)
        if noteIndex >= 0 && noteIndex < 36 {
            return periods[ft][noteIndex]
        }
        if noteIndex < 0 {
            let octavesDown = (-noteIndex + 11) / 12
            let baseIndex = noteIndex + octavesDown * 12
            let base = UInt32(periods[ft][max(0, min(35, baseIndex))])
            return UInt16(min(4095, base << octavesDown))
        } else {
            let octavesUp = (noteIndex - 36) / 12 + 1
            let baseIndex = noteIndex - octavesUp * 12
            let base = UInt32(periods[ft][max(0, min(35, baseIndex))])
            return UInt16(max(28, base >> octavesUp))
        }
    }

    /// Find the closest note index (0 = C-1 .. 35 = B-3, or extended -12..59) for a given Amiga period.
    public static func nearestNoteIndex(forPeriod period: UInt16, finetune: Int8 = 0) -> Int? {
        guard period > 0 else { return nil }
        let ft = finetuneIndex(from: finetune)
        let table = periods[ft]

        // Standard 3 octaves first
        if period >= 108 && period <= 907 {
            var bestIdx = 0
            var bestDiff = Int.max
            for i in 0..<36 {
                let diff = abs(Int(table[i]) - Int(period))
                if diff < bestDiff {
                    bestDiff = diff
                    bestIdx = i
                }
            }
            return bestIdx
        }

        // Extended octaves (C-0..B-0 or C-4..B-5)
        var bestIdx = 0
        var bestDiff = Int.max
        for idx in -12..<60 {
            let p = self.period(forNoteIndex: idx, finetune: finetune)
            let diff = abs(Int(p) - Int(period))
            if diff < bestDiff {
                bestDiff = diff
                bestIdx = idx
            }
        }
        return bestIdx
    }

    /// Format a note index (0 = C-1, 12 = C-2, 24 = C-3, -12 = C-0, 36 = C-4) as a 3-char tracker string.
    public static func noteString(forNoteIndex noteIndex: Int) -> String {
        let octave = Int(floor(Double(noteIndex) / 12.0)) + 1
        var semitone = noteIndex % 12
        if semitone < 0 { semitone += 12 }
        return "\(noteNames[semitone])\(octave)"
    }

    /// Format a period directly into a 3-character tracker note string (e.g. "C-2", "F#1", "---").
    public static func noteString(forPeriod period: UInt16) -> String {
        guard period > 0, let idx = nearestNoteIndex(forPeriod: period) else {
            return "---"
        }
        return noteString(forNoteIndex: idx)
    }

    /// Sample playback frequency in Hz for a given Amiga period (PAL clock).
    public static func frequencyHz(forPeriod period: Double) -> Double {
        guard period > 0 else { return 0 }
        return palHalfClock / period
    }
}
