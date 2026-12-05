import Foundation

/// A single cell in a tracker pattern (one row, one channel).
public struct PatternCell: Equatable, Hashable, Codable, Sendable {
    /// Amiga ProTracker period (0 = no note; 113..856 standard C-1..B-3).
    public var period: UInt16
    /// Sample number (0 = none / keep current, 1..31 = sample slot).
    public var sample: UInt8
    /// Effect command nibble (0x0..0xF).
    public var effect: UInt8
    /// Effect parameter byte (0x00..0xFF).
    public var effectParam: UInt8

    public init(period: UInt16 = 0, sample: UInt8 = 0, effect: UInt8 = 0, effectParam: UInt8 = 0) {
        self.period = period
        self.sample = sample
        self.effect = effect & 0x0F
        self.effectParam = effectParam
    }

    public static let empty = PatternCell()

    public var isEmpty: Bool {
        period == 0 && sample == 0 && effect == 0 && effectParam == 0
    }

    public var noteString: String {
        PeriodTable.noteString(forPeriod: period)
    }

    public var sampleString: String {
        sample == 0 ? "--" : String(format: "%02X", sample)
    }

    public var effectString: String {
        if effect == 0 && effectParam == 0 {
            return "---"
        }
        return String(format: "%X%02X", effect & 0x0F, effectParam)
    }

    /// Standard ProTracker / NoiseTracker display string, e.g. "C-2 01 C40" or "--- -- ---".
    public var formatted: String {
        "\(noteString) \(sampleString) \(effectString)"
    }
}

/// A 64-row tracker pattern across N channels.
public struct Pattern: Equatable, Codable, Sendable {
    public static let defaultRowCount = 64

    public var channelCount: Int
    public var rowCount: Int
    /// Flat row-major array: index = row * channelCount + channel.
    public var cells: [PatternCell]

    public init(channelCount: Int = 4, rowCount: Int = Pattern.defaultRowCount) {
        self.channelCount = max(1, channelCount)
        self.rowCount = max(1, rowCount)
        self.cells = Array(repeating: .empty, count: self.channelCount * self.rowCount)
    }

    public subscript(row: Int, channel: Int) -> PatternCell {
        get {
            guard row >= 0, row < rowCount, channel >= 0, channel < channelCount else {
                return .empty
            }
            return cells[row * channelCount + channel]
        }
        set {
            guard row >= 0, row < rowCount, channel >= 0, channel < channelCount else {
                return
            }
            cells[row * channelCount + channel] = newValue
        }
    }

    /// Resize channel count while preserving existing channel data.
    public mutating func resizeChannels(to newCount: Int) {
        let clamped = max(1, min(16, newCount))
        guard clamped != channelCount else { return }
        var newCells = Array(repeating: PatternCell.empty, count: rowCount * clamped)
        let copyCount = min(channelCount, clamped)
        for row in 0..<rowCount {
            for ch in 0..<copyCount {
                newCells[row * clamped + ch] = cells[row * channelCount + ch]
            }
        }
        channelCount = clamped
        cells = newCells
    }

    public mutating func clear() {
        cells = Array(repeating: .empty, count: rowCount * channelCount)
    }
}

/// An Amiga 8-bit signed PCM sample (ProTracker supports 31 sample slots, 1-indexed).
public struct Sample: Equatable, Identifiable, Sendable {
    /// 1-based slot index (1..31).
    public let id: Int
    public var name: String
    /// Signed 8-bit PCM audio data (-128..127).
    public var data: [Int8]
    /// Signed finetune (-8..+7).
    public var finetune: Int8
    /// Default volume (0..64).
    public var volume: UInt8
    /// Loop start offset in samples (even-aligned in .mod format).
    public var loopStart: Int
    /// Loop length in samples (> 2 enables looping in ProTracker).
    public var loopLength: Int

    public init(
        id: Int,
        name: String = "",
        data: [Int8] = [],
        finetune: Int8 = 0,
        volume: UInt8 = 64,
        loopStart: Int = 0,
        loopLength: Int = 0
    ) {
        self.id = id
        self.name = name
        self.data = data
        self.finetune = max(-8, min(7, finetune))
        self.volume = min(64, volume)
        self.loopStart = max(0, loopStart)
        self.loopLength = max(0, loopLength)
    }

    public var isEmpty: Bool {
        data.isEmpty
    }

    public var isLooped: Bool {
        loopLength > 2 && loopStart < data.count
    }

    public var effectiveLoopEnd: Int {
        min(data.count, loopStart + loopLength)
    }
}

/// Known Amiga .mod format variants.
public enum ModFormatTag: String, Equatable, CaseIterable, Sendable {
    case mk = "M.K."
    case mkExtended = "M!K!"
    case flt4 = "FLT4"
    case chn4 = "4CHN"
    case chn6 = "6CHN"
    case chn8 = "8CHN"
    case flt8 = "FLT8"
    case chn10 = "10CH"
    case chn12 = "12CH"
    case chn16 = "16CH"
    case soundtracker15 = "ST15"

    public static func defaultTag(channelCount: Int, patternCount: Int) -> ModFormatTag {
        switch channelCount {
        case 4:
            return patternCount > 64 ? .mkExtended : .mk
        case 6: return .chn6
        case 8: return .chn8
        case 10: return .chn10
        case 12: return .chn12
        case 16: return .chn16
        default: return .mk
        }
    }
}

/// Complete in-memory representation of a ProTracker / NoiseTracker module.
public struct TrackerModule: Equatable, Sendable {
    public static let maxSamples = 31
    public static let maxOrders = 128

    public var title: String
    public var channelCount: Int
    public var formatTag: ModFormatTag
    /// 31 sample slots (indices 0..30 correspond to sample numbers 1..31).
    public var samples: [Sample]
    /// Song sequence: each entry is a pattern index (0..<patterns.count).
    public var orders: [Int]
    /// Restart position (song loop point, 0..<orders.count).
    public var restartPosition: Int
    /// Pattern bank.
    public var patterns: [Pattern]
    /// Default initial speed (ticks per row, ProTracker default = 6).
    public var initialSpeed: Int
    /// Default initial tempo (BPM, ProTracker default = 125).
    public var initialBPM: Int

    public init(
        title: String = "Untitled",
        channelCount: Int = 4,
        formatTag: ModFormatTag? = nil,
        samples: [Sample]? = nil,
        orders: [Int] = [0],
        restartPosition: Int = 0,
        patterns: [Pattern]? = nil,
        initialSpeed: Int = 6,
        initialBPM: Int = 125
    ) {
        let clampedChannels = max(4, min(16, channelCount))
        self.title = title
        self.channelCount = clampedChannels
        self.patterns = patterns ?? [Pattern(channelCount: clampedChannels)]
        self.orders = orders.isEmpty ? [0] : orders
        self.restartPosition = max(0, min(self.orders.count - 1, restartPosition))
        self.formatTag = formatTag ?? ModFormatTag.defaultTag(channelCount: clampedChannels, patternCount: self.patterns.count)
        if let samples, samples.count == Self.maxSamples {
            self.samples = samples
        } else {
            var bank = (1...Self.maxSamples).map { Sample(id: $0) }
            if let samples {
                for s in samples where s.id >= 1 && s.id <= Self.maxSamples {
                    bank[s.id - 1] = s
                }
            }
            self.samples = bank
        }
        self.initialSpeed = max(1, min(31, initialSpeed))
        self.initialBPM = max(32, min(255, initialBPM))
    }

    public mutating func setChannelCount(_ newCount: Int) {
        let clamped = max(4, min(16, newCount))
        guard clamped != channelCount else { return }
        channelCount = clamped
        for i in patterns.indices {
            patterns[i].resizeChannels(to: clamped)
        }
        formatTag = ModFormatTag.defaultTag(channelCount: clamped, patternCount: patterns.count)
    }

    public func sample(number: Int) -> Sample? {
        guard number >= 1 && number <= samples.count else { return nil }
        return samples[number - 1]
    }

    /// Estimate total song duration in seconds by simulating order flow, Fxx speed/BPM, and Dxx/Bxx jumps.
    public func estimatedDurationSeconds() -> Double {
        guard !orders.isEmpty, !patterns.isEmpty else { return 0 }
        var speed = initialSpeed
        var bpm = initialBPM
        var totalSeconds = 0.0
        var visitedOrders: Set<Int> = []
        var orderIdx = 0
        var startRow = 0

        while orderIdx >= 0 && orderIdx < orders.count && !visitedOrders.contains(orderIdx) {
            visitedOrders.insert(orderIdx)
            let patIdx = min(patterns.count - 1, max(0, orders[orderIdx]))
            let pat = patterns[patIdx]
            var nextOrder = orderIdx + 1
            var nextRow = 0

            for row in startRow..<64 {
                var jumped = false
                for ch in 0..<pat.channelCount {
                    let cell = pat[row, ch]
                    switch cell.effect {
                    case 0xF:
                        if cell.effectParam > 0 && cell.effectParam <= 0x1F {
                            speed = Int(cell.effectParam)
                        } else if cell.effectParam >= 0x20 {
                            bpm = Int(cell.effectParam)
                        }
                    case 0xB:
                        nextOrder = Int(cell.effectParam)
                        nextRow = 0
                        jumped = true
                    case 0xD:
                        let r = min(63, Int((cell.effectParam >> 4) & 0x0F) * 10 + Int(cell.effectParam & 0x0F))
                        nextRow = r
                        jumped = true
                    default:
                        break
                    }
                }
                let tickSeconds = 2.5 / Double(max(32, bpm))
                totalSeconds += Double(max(1, speed)) * tickSeconds
                if jumped { break }
            }

            orderIdx = nextOrder
            startRow = nextRow
        }
        return totalSeconds
    }
}

/// Human-readable descriptions of ProTracker / NoiseTracker effects for the status bar.
public enum EffectReference {
    public static func describe(effect: UInt8, param: UInt8) -> String {
        if effect == 0 && param == 0 {
            return "No effect"
        }
        let x = (param >> 4) & 0x0F
        let y = param & 0x0F
        switch effect & 0x0F {
        case 0x0:
            return String(format: "0%02X  Arpeggio: base, +%d st, +%d st", param, x, y)
        case 0x1:
            return String(format: "1%02X  Portamento Up (speed %d)", param, param)
        case 0x2:
            return String(format: "2%02X  Portamento Down (speed %d)", param, param)
        case 0x3:
            return String(format: "3%02X  Tone Portamento (speed %d)", param, param)
        case 0x4:
            return String(format: "4%02X  Vibrato (speed %d, depth %d)", param, x, y)
        case 0x5:
            return String(format: "5%02X  Tone Portamento + Vol Slide (+%d / -%d)", param, x, y)
        case 0x6:
            return String(format: "6%02X  Vibrato + Vol Slide (+%d / -%d)", param, x, y)
        case 0x7:
            return String(format: "7%02X  Tremolo (speed %d, depth %d)", param, x, y)
        case 0x8:
            return String(format: "8%02X  Set Panning (%02X)", param, param)
        case 0x9:
            return String(format: "9%02X  Sample Offset (%d bytes)", param, Int(param) * 256)
        case 0xA:
            return String(format: "A%02X  Volume Slide (+%d / -%d)", param, x, y)
        case 0xB:
            return String(format: "B%02X  Position Jump to order %02X", param, param)
        case 0xC:
            return String(format: "C%02X  Set Volume (%d / 64)", param, min(64, Int(param)))
        case 0xD:
            let row = Int(x) * 10 + Int(y)
            return String(format: "D%02X  Pattern Break to row %02d", param, row)
        case 0xE:
            switch x {
            case 0x0: return y == 0 ? "E00  Amiga LED Filter OFF" : "E01  Amiga LED Filter ON"
            case 0x1: return "E1\(String(format: "%X", y))  Fine Portamento Up (\(y))"
            case 0x2: return "E2\(String(format: "%X", y))  Fine Portamento Down (\(y))"
            case 0x5: return "E5\(String(format: "%X", y))  Set Finetune (\(PeriodTable.signedFinetune(from: y)))"
            case 0x6: return y == 0 ? "E60  Set Pattern Loop Start" : "E6\(String(format: "%X", y))  Loop Pattern \(y)x"
            case 0x9: return "E9\(String(format: "%X", y))  Retrigger Note every \(y) ticks"
            case 0xA: return "EA\(String(format: "%X", y))  Fine Volume Up (+\(y))"
            case 0xB: return "EB\(String(format: "%X", y))  Fine Volume Down (-\(y))"
            case 0xC: return "EC\(String(format: "%X", y))  Note Cut at tick \(y)"
            case 0xD: return "ED\(String(format: "%X", y))  Note Delay by \(y) ticks"
            case 0xE: return "EE\(String(format: "%X", y))  Pattern Delay (\(y) rows)"
            default: return String(format: "E%02X  Extended Effect", param)
            }
        case 0xF:
            if param == 0 {
                return "F00  Stop / No-op"
            } else if param <= 0x1F {
                return String(format: "F%02X  Set Speed (%d ticks/row)", param, param)
            } else {
                return String(format: "F%02X  Set Tempo (%d BPM)", param, param)
            }
        default:
            return ""
        }
    }
}
