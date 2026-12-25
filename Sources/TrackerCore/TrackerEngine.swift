import Foundation
import AVFoundation
import os

/// Authentic Amiga hardware output flavor presets.
public enum AmigaHardwareProfile: String, CaseIterable, Identifiable, Sendable {
    case a500 = "A500"
    case a1200 = "A1200"
    case studio = "Studio"

    public var id: String { rawValue }

    /// Fixed hardware output low-pass cutoff in Hz (nil = clean full bandwidth).
    public var fixedCutoffHz: Double? {
        switch self {
        case .a500: return 4_500.0   // Warm Amiga 500 fixed RC output filter
        case .a1200: return 11_000.0 // Brighter Amiga 1200 output stage
        case .studio: return nil     // Clean studio full-range
        }
    }

    public var defaultStereoSeparation: Float {
        switch self {
        case .a500: return 0.92
        case .a1200: return 0.80
        case .studio: return 0.70
        }
    }

    public var defaultLinearInterpolation: Bool {
        switch self {
        case .a500, .a1200: return false
        case .studio: return true
        }
    }
}

/// Snapshot of real-time engine state for the UI (60fps telemetry).
public struct PlaybackTelemetry {
    public var isPlaying: Bool
    public var orderIndex: Int
    public var patternIndex: Int
    public var row: Int
    public var speed: Int
    public var bpm: Int
    public var elapsedSeconds: Double
    public var songLoopCount: Int
    public var ledFilterEnabled: Bool
    /// Peak output level per channel (0.0...1.0).
    public var channelPeaks: [Float]
    /// Recent waveform samples per channel (64 samples each, -1.0...1.0) for live oscilloscopes.
    public var channelScopes: [[Float]]
    /// Master stereo peak (left, right).
    public var masterPeakL: Float
    public var masterPeakR: Float
}

/// Real-time Amiga Paula-inspired ProTracker / NoiseTracker replay & live-jamming engine.
public final class TrackerEngine {
    public static let scopeSampleCount = 64

    // ProTracker sine table (0..31 -> 0..255)
    private static let vibratoSine: [Int] = [
          0,  24,  49,  74,  97, 120, 141, 161,
        180, 197, 212, 224, 235, 244, 250, 253,
        255, 253, 250, 244, 235, 224, 212, 197,
        180, 161, 141, 120,  97,  74,  49,  24
    ]

    private struct ChannelState {
        var sampleNumber: Int = 0
        var samplePos: Double = 0.0
        var isActive: Bool = false

        var basePeriod: Int = 0
        var currentPeriod: Int = 0
        var finetune: Int8 = 0
        var volume: Int = 0 // 0..64
        var pan: Float = 0.0 // -1 (L) .. +1 (R)

        // Effect memory
        var currentEffect: UInt8 = 0
        var currentParam: UInt8 = 0
        var portaTargetPeriod: Int = 0
        var portaSpeed: Int = 0
        var vibratoSpeed: Int = 0
        var vibratoDepth: Int = 0
        var vibratoPos: Int = 0
        var tremoloSpeed: Int = 0
        var tremoloDepth: Int = 0
        var tremoloPos: Int = 0
        var tremoloOffset: Int = 0
        var sampleOffsetMemory: Int = 0
        var loopRow: Int = 0
        var loopCounter: Int = 0

        // Delayed note (EDx)
        var pendingCell: PatternCell?
        var delayTicks: Int = 0

        // Telemetry
        var peak: Float = 0.0
        var scope: [Float] = Array(repeating: 0, count: TrackerEngine.scopeSampleCount)
        var scopeWriteIndex: Int = 0
        var scopeDecimator: Int = 0
    }

    private let lock = NSLock()
    private var module: TrackerModule
    private var channels: [ChannelState] = []
    private var previewChannel = ChannelState()

    // Playback transport state
    private var isPlaying: Bool = false
    private var playPatternOnly: Bool = false
    private var orderIndex: Int = 0
    private var patternIndex: Int = 0
    private var currentRow: Int = 0
    private var speed: Int = 6
    private var bpm: Int = 125
    private var currentTick: Int = 0
    private var samplesUntilNextTick: Double = 0.0
    private var patternDelayRemaining: Int = 0
    private var isPatternDelayActive: Bool = false

    // Pattern flow overrides
    private var nextOrderOverride: Int?
    private var nextRowOverride: Int?
    private var rowLoopRange: ClosedRange<Int>? = nil

    // Mixer & Amiga hardware emulation settings
    private var mutedChannels: Set<Int> = []
    private var soloChannels: Set<Int> = []
    private var stereoSeparation: Float = 0.72 // 0 = mono, 1 = classic Amiga hard LRRL
    private var masterVolume: Float = 0.8
    private var ledFilterEnabled: Bool = false
    private var linearInterpolation: Bool = true
    private var hardwareProfile: AmigaHardwareProfile = .studio
    private var elapsedSeconds: Double = 0.0
    private var songLoopCount: Int = 0

    // Fixed hardware output stage 1-pole filter state (A500 ~4.5kHz / A1200 ~11kHz)
    private var hwLpL: Float = 0
    private var hwLpR: Float = 0

    // 2-pole Amiga A500 LED low-pass filter state (~3.3 kHz)
    private var lpL1: Float = 0, lpL2: Float = 0
    private var lpR1: Float = 0, lpR2: Float = 0
    private var masterPeakL: Float = 0
    private var masterPeakR: Float = 0

    // AVAudioEngine
    private let audioEngine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private var sampleRate: Double = 44_100.0
    private var engineRunning: Bool = false

    /// Optional callback fired whenever a pattern row is triggered (used for hardware MIDI Out sequencing).
    public var onRowTriggered: ((_ cells: [PatternCell], _ muted: Set<Int>, _ solo: Set<Int>) -> Void)?

    public init(module: TrackerModule = DemoModuleFactory.makeDemoModule()) {
        self.module = module
        self.speed = module.initialSpeed
        self.bpm = module.initialBPM
        self.channels = Self.makeChannels(count: module.channelCount)
    }

    deinit {
        stopAudioGraph()
    }

    // MARK: - Audio Graph Lifecycle

    public func startAudioGraph() throws {
        lock.lock()
        if engineRunning {
            lock.unlock()
            return
        }
        lock.unlock()

        let outputFormat = audioEngine.outputNode.outputFormat(forBus: 0)
        let sr = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44_100.0
        guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else {
            return
        }

        lock.lock()
        self.sampleRate = sr
        lock.unlock()

        let node = AVAudioSourceNode(format: stereoFormat) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            self.renderAudio(left: leftPtr, right: rightPtr, frameCount: Int(frameCount))
            return noErr
        }

        self.sourceNode = node
        audioEngine.attach(node)
        audioEngine.connect(node, to: audioEngine.mainMixerNode, format: stereoFormat)
        try audioEngine.start()

        lock.lock()
        engineRunning = true
        lock.unlock()
    }

    public func stopAudioGraph() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        lock.lock()
        engineRunning = false
        lock.unlock()
    }

    // MARK: - Public Controls

    public func loadModule(_ newModule: TrackerModule) {
        lock.lock()
        defer { lock.unlock() }
        self.module = newModule
        self.isPlaying = false
        self.orderIndex = 0
        self.patternIndex = newModule.orders.first ?? 0
        self.currentRow = 0
        self.speed = newModule.initialSpeed
        self.bpm = newModule.initialBPM
        self.currentTick = 0
        self.samplesUntilNextTick = 0
        self.elapsedSeconds = 0
        self.songLoopCount = 0
        self.patternDelayRemaining = 0
        self.isPatternDelayActive = false
        self.nextOrderOverride = nil
        self.nextRowOverride = nil
        self.mutedChannels = []
        self.soloChannels = []
        self.channels = Self.makeChannels(count: newModule.channelCount)
        self.previewChannel = ChannelState()
    }

    /// Synchronize live edits from the UI into the engine without stopping playback.
    public func syncModule(_ updated: TrackerModule) {
        lock.lock()
        defer { lock.unlock() }
        let oldCount = module.channelCount
        self.module = updated
        if updated.channelCount != oldCount {
            let oldChannels = self.channels
            var newChannels = Self.makeChannels(count: updated.channelCount)
            for i in 0..<min(oldChannels.count, newChannels.count) {
                newChannels[i] = oldChannels[i]
            }
            self.channels = newChannels
        }
        if orderIndex >= updated.orders.count {
            orderIndex = max(0, updated.orders.count - 1)
        }
        if patternIndex >= updated.patterns.count {
            patternIndex = max(0, updated.patterns.count - 1)
        }
    }

    public func play(fromOrder: Int? = nil, patternOnly: Bool = false, patternIndex explicitPattern: Int? = nil) {
        lock.lock()
        defer { lock.unlock() }
        self.playPatternOnly = patternOnly
        if let explicitPattern {
            self.patternIndex = max(0, min(module.patterns.count - 1, explicitPattern))
        } else if let fromOrder {
            self.orderIndex = max(0, min(module.orders.count - 1, fromOrder))
            self.patternIndex = module.orders[self.orderIndex]
        } else if !patternOnly {
            self.orderIndex = max(0, min(module.orders.count - 1, self.orderIndex))
            self.patternIndex = module.orders[self.orderIndex]
        }
        self.currentRow = 0
        self.currentTick = 0
        self.speed = module.initialSpeed
        self.bpm = module.initialBPM
        self.samplesUntilNextTick = 0
        self.elapsedSeconds = 0
        self.songLoopCount = 0
        self.patternDelayRemaining = 0
        self.isPatternDelayActive = false
        self.nextOrderOverride = nil
        self.nextRowOverride = nil
        for i in channels.indices {
            channels[i].isActive = false
            channels[i].loopCounter = 0
            channels[i].loopRow = 0
        }
        self.isPlaying = true
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        self.isPlaying = false
        for i in channels.indices {
            channels[i].isActive = false
        }
    }

    public func setPosition(order: Int, row: Int = 0) {
        lock.lock()
        defer { lock.unlock() }
        let clampedOrder = max(0, min(module.orders.count - 1, order))
        self.orderIndex = clampedOrder
        self.patternIndex = module.orders[clampedOrder]
        self.currentRow = max(0, min(63, row))
        self.currentTick = 0
        self.samplesUntilNextTick = 0
    }

    /// Jump/scrub playback directly to a specific row in the current pattern.
    public func scrubToRow(_ row: Int) {
        lock.lock()
        defer { lock.unlock() }
        self.currentRow = max(0, min(63, row))
        self.currentTick = 0
        self.samplesUntilNextTick = 0
    }

    /// Restrict playback to a sub-range of rows (e.g. 16-row bar loop 16...31), or nil for full pattern.
    public func setRowLoopRange(_ range: ClosedRange<Int>?) {
        lock.lock()
        defer { lock.unlock() }
        if let r = range {
            let lo = max(0, min(63, r.lowerBound))
            let hi = max(lo, min(63, r.upperBound))
            self.rowLoopRange = lo...hi
            if currentRow < lo || currentRow > hi {
                currentRow = lo
            }
        } else {
            self.rowLoopRange = nil
        }
    }

    public func setSpeed(_ newSpeed: Int) {
        lock.lock()
        defer { lock.unlock() }
        self.speed = max(1, min(31, newSpeed))
    }

    public func setBPM(_ newBPM: Int) {
        lock.lock()
        defer { lock.unlock() }
        self.bpm = max(32, min(255, newBPM))
    }

    public func setStereoSeparation(_ value: Float) {
        lock.lock()
        defer { lock.unlock() }
        self.stereoSeparation = max(0, min(1, value))
    }

    public func setMasterVolume(_ value: Float) {
        lock.lock()
        defer { lock.unlock() }
        self.masterVolume = max(0, min(1.5, value))
    }

    public func setLEDFilter(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        self.ledFilterEnabled = enabled
    }

    public func setLinearInterpolation(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        self.linearInterpolation = enabled
    }

    public func setHardwareProfile(_ profile: AmigaHardwareProfile) {
        lock.lock()
        defer { lock.unlock() }
        self.hardwareProfile = profile
        self.stereoSeparation = profile.defaultStereoSeparation
        self.linearInterpolation = profile.defaultLinearInterpolation
    }

    public func setMutedChannels(_ muted: Set<Int>) {
        lock.lock()
        defer { lock.unlock() }
        self.mutedChannels = muted
    }

    public func setSoloChannels(_ solo: Set<Int>) {
        lock.lock()
        defer { lock.unlock() }
        self.soloChannels = solo
    }

    /// Trigger a live preview note (for QWERTY piano jamming & sample audition).
    public func triggerPreviewNote(period: UInt16, sampleNumber: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard let smp = module.sample(number: sampleNumber), !smp.isEmpty else { return }
        previewChannel.sampleNumber = sampleNumber
        previewChannel.samplePos = 0.0
        previewChannel.basePeriod = Int(period)
        previewChannel.currentPeriod = Int(period)
        previewChannel.finetune = smp.finetune
        previewChannel.volume = Int(smp.volume)
        previewChannel.isActive = true
    }

    public func stopPreviewNote() {
        lock.lock()
        defer { lock.unlock() }
        previewChannel.isActive = false
    }

    /// Fetch live UI telemetry (call from a 60Hz timer on the main actor).
    public func snapshotTelemetry() -> PlaybackTelemetry {
        lock.lock()
        defer { lock.unlock() }

        var peaks: [Float] = []
        var scopes: [[Float]] = []
        peaks.reserveCapacity(channels.count)
        scopes.reserveCapacity(channels.count)

        for i in channels.indices {
            peaks.append(channels[i].peak)
            // Decay peak slightly on read
            channels[i].peak *= 0.85

            // Unroll ring buffer so scope renders left-to-right cleanly
            let count = Self.scopeSampleCount
            let start = channels[i].scopeWriteIndex
            var ordered = [Float](repeating: 0, count: count)
            for j in 0..<count {
                ordered[j] = channels[i].scope[(start + j) % count]
            }
            scopes.append(ordered)
        }

        let mL = masterPeakL
        let mR = masterPeakR
        masterPeakL *= 0.85
        masterPeakR *= 0.85

        return PlaybackTelemetry(
            isPlaying: isPlaying,
            orderIndex: orderIndex,
            patternIndex: patternIndex,
            row: currentRow,
            speed: speed,
            bpm: bpm,
            elapsedSeconds: elapsedSeconds,
            songLoopCount: songLoopCount,
            ledFilterEnabled: ledFilterEnabled,
            channelPeaks: peaks,
            channelScopes: scopes,
            masterPeakL: mL,
            masterPeakR: mR
        )
    }

    /// Deterministic offline stereo render (useful for unit tests and WAV export).
    public func renderOffline(frameCount: Int, sampleRate: Double = 44_100.0) -> (left: [Float], right: [Float]) {
        lock.lock()
        self.sampleRate = sampleRate
        lock.unlock()

        var left = [Float](repeating: 0, count: frameCount)
        var right = [Float](repeating: 0, count: frameCount)
        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                renderAudio(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frameCount: frameCount)
            }
        }
        return (left, right)
    }

    // MARK: - Core Audio Render Loop

    private func renderAudio(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frameCount: Int) {
        lock.lock()
        defer { lock.unlock() }

        let sr = sampleRate
        let chCount = channels.count
        let gainNorm: Float = 1.0 / max(2.0, Float(chCount) * 0.55)

        // Precompute 1-pole LED filter coefficient (~3.3 kHz cutoff) and fixed hardware RC stage
        let ledAlpha: Float = Float(1.0 - exp(-2.0 * Double.pi * 3300.0 / sr))
        let hwAlpha: Float? = hardwareProfile.fixedCutoffHz.map { Float(1.0 - exp(-2.0 * Double.pi * $0 / sr)) }

        if isPlaying {
            elapsedSeconds += Double(frameCount) / sr
        }

        for frame in 0..<frameCount {
            if isPlaying {
                if samplesUntilNextTick <= 0 {
                    processTick()
                    let ticksPerSecond = Double(bpm) * 2.0 / 5.0
                    samplesUntilNextTick += sr / max(1.0, ticksPerSecond)
                }
                samplesUntilNextTick -= 1.0
            }

            var mixL: Float = 0.0
            var mixR: Float = 0.0

            // Mix tracker channels
            for ch in 0..<chCount {
                let isMuted: Bool
                if !soloChannels.isEmpty {
                    isMuted = !soloChannels.contains(ch)
                } else {
                    isMuted = mutedChannels.contains(ch)
                }

                let sampleVal = stepChannel(&channels[ch], sampleRate: sr)
                let outVal: Float = isMuted ? 0.0 : sampleVal

                // Telemetry
                let absVal = abs(outVal)
                if absVal > channels[ch].peak {
                    channels[ch].peak = min(1.0, absVal)
                }
                channels[ch].scopeDecimator += 1
                if channels[ch].scopeDecimator >= 4 {
                    channels[ch].scopeDecimator = 0
                    channels[ch].scope[channels[ch].scopeWriteIndex] = outVal
                    channels[ch].scopeWriteIndex = (channels[ch].scopeWriteIndex + 1) % Self.scopeSampleCount
                }

                // Classic Amiga LRRL panning scaled by stereoSeparation
                let pan = channels[ch].pan * stereoSeparation
                let gainL = 0.5 * (1.0 - pan)
                let gainR = 0.5 * (1.0 + pan)
                mixL += outVal * gainL
                mixR += outVal * gainR
            }

            // Mix live preview channel
            if previewChannel.isActive {
                let pVal = stepChannel(&previewChannel, sampleRate: sr) * 0.75
                mixL += pVal * 0.7
                mixR += pVal * 0.7
            }

            mixL *= gainNorm * masterVolume
            mixR *= gainNorm * masterVolume

            // Fixed Amiga A500 / A1200 analog output stage filter
            if let hwAlpha {
                hwLpL += hwAlpha * (mixL - hwLpL)
                hwLpR += hwAlpha * (mixR - hwLpR)
                mixL = hwLpL
                mixR = hwLpR
            }

            // Optional Amiga A500 LED low-pass filter (2 cascaded 1-pole stages = 12dB/oct)
            if ledFilterEnabled {
                lpL1 += ledAlpha * (mixL - lpL1)
                lpL2 += ledAlpha * (lpL1 - lpL2)
                mixL = lpL2

                lpR1 += ledAlpha * (mixR - lpR1)
                lpR2 += ledAlpha * (lpR1 - lpR2)
                mixR = lpR2
            }

            // Transparent soft-knee master limiter (linear below 0.85, smooth tanh saturation above)
            let outL = Self.softLimit(mixL)
            let outR = Self.softLimit(mixR)

            left[frame] = outL
            right[frame] = outR

            if abs(outL) > masterPeakL { masterPeakL = abs(outL) }
            if abs(outR) > masterPeakR { masterPeakR = abs(outR) }
        }
    }

    private func stepChannel(_ ch: inout ChannelState, sampleRate: Double) -> Float {
        guard ch.isActive, ch.currentPeriod > 0, ch.sampleNumber >= 1, ch.sampleNumber <= module.samples.count else {
            return 0.0
        }
        let smp = module.samples[ch.sampleNumber - 1]
        let count = smp.data.count
        guard count > 0 else {
            ch.isActive = false
            return 0.0
        }

        let intIdx = Int(ch.samplePos)
        if intIdx >= count {
            if smp.isLooped {
                let loopLen = max(2, smp.effectiveLoopEnd - smp.loopStart)
                ch.samplePos = Double(smp.loopStart) + (ch.samplePos - Double(smp.loopStart)).truncatingRemainder(dividingBy: Double(loopLen))
            } else {
                ch.isActive = false
                return 0.0
            }
        }

        let idx0 = max(0, min(count - 1, Int(ch.samplePos)))
        let rawVal: Float
        if linearInterpolation {
            let frac = Float(ch.samplePos - floor(ch.samplePos))
            let idx1: Int
            if idx0 + 1 < count {
                idx1 = idx0 + 1
            } else if smp.isLooped {
                idx1 = smp.loopStart
            } else {
                idx1 = idx0
            }
            let s0 = Float(smp.data[idx0]) / 128.0
            let s1 = Float(smp.data[idx1]) / 128.0
            rawVal = s0 + (s1 - s0) * frac
        } else {
            rawVal = Float(smp.data[idx0]) / 128.0
        }

        // Advance phase using PAL Paula clock
        let freq = PeriodTable.frequencyHz(forPeriod: Double(ch.currentPeriod))
        ch.samplePos += freq / sampleRate

        if smp.isLooped {
            let loopEnd = Double(smp.effectiveLoopEnd)
            let loopLen = Double(max(2, smp.effectiveLoopEnd - smp.loopStart))
            if ch.samplePos >= loopEnd {
                ch.samplePos = Double(smp.loopStart) + (ch.samplePos - Double(smp.loopStart)).truncatingRemainder(dividingBy: loopLen)
            }
        } else if ch.samplePos >= Double(count) {
            ch.isActive = false
        }

        let effectiveVol = max(0, min(64, ch.volume + ch.tremoloOffset))
        return rawVal * (Float(effectiveVol) / 64.0)
    }

    // MARK: - ProTracker / NoiseTracker Tick & Effect Sequencer

    private func processTick() {
        if currentTick == 0 {
            if !isPatternDelayActive {
                processRow()
            }
        } else {
            processSubTickEffects()
        }

        currentTick += 1
        if currentTick >= speed {
            currentTick = 0
            if patternDelayRemaining > 0 {
                patternDelayRemaining -= 1
                isPatternDelayActive = true
            } else {
                isPatternDelayActive = false
                advanceRow()
            }
        }
    }

    private func processRow() {
        guard patternIndex >= 0 && patternIndex < module.patterns.count else { return }
        let pattern = module.patterns[patternIndex]
        let chCount = min(channels.count, pattern.channelCount)
        var rowCells: [PatternCell] = []
        if onRowTriggered != nil {
            rowCells.reserveCapacity(chCount)
        }

        for ch in 0..<chCount {
            let cell = pattern[currentRow, ch]
            if onRowTriggered != nil {
                rowCells.append(cell)
            }
            channels[ch].currentEffect = cell.effect
            channels[ch].currentParam = cell.effectParam
            channels[ch].tremoloOffset = 0

            // Note Delay (EDx): defer triggering until tick x
            if cell.effect == 0xE && (cell.effectParam >> 4) == 0xD && (cell.effectParam & 0x0F) > 0 {
                channels[ch].pendingCell = cell
                channels[ch].delayTicks = Int(cell.effectParam & 0x0F)
                continue
            }

            triggerCell(cell, channelIndex: ch)
        }

        if let callback = onRowTriggered {
            let mutedSnap = mutedChannels
            let soloSnap = soloChannels
            callback(rowCells, mutedSnap, soloSnap)
        }
    }

    private func triggerCell(_ cell: PatternCell, channelIndex ch: Int) {
        let isTonePorta = (cell.effect == 0x3 || cell.effect == 0x5)

        // 1. Sample change
        if cell.sample > 0 && Int(cell.sample) <= module.samples.count {
            channels[ch].sampleNumber = Int(cell.sample)
            let smp = module.samples[Int(cell.sample) - 1]
            channels[ch].volume = Int(smp.volume)
            channels[ch].finetune = smp.finetune
        }

        // 2. Note trigger (with finetune adjustment)
        if cell.period > 0 {
            let adjustedPeriod: Int
            if let noteIdx = PeriodTable.nearestNoteIndex(forPeriod: cell.period, finetune: 0) {
                adjustedPeriod = Int(PeriodTable.period(forNoteIndex: noteIdx, finetune: channels[ch].finetune))
            } else {
                adjustedPeriod = Int(cell.period)
            }

            if isTonePorta {
                channels[ch].portaTargetPeriod = adjustedPeriod
            } else {
                channels[ch].basePeriod = adjustedPeriod
                channels[ch].currentPeriod = adjustedPeriod
                channels[ch].samplePos = 0.0
                channels[ch].isActive = true
                channels[ch].vibratoPos = 0
                channels[ch].tremoloPos = 0
            }
        }

        // 3. Tick-0 effects
        let fx = cell.effect
        let param = cell.effectParam
        let x = Int((param >> 4) & 0x0F)
        let y = Int(param & 0x0F)

        switch fx {
        case 0x3: // Tone Portamento
            if param > 0 { channels[ch].portaSpeed = Int(param) }
        case 0x4: // Vibrato
            if x > 0 { channels[ch].vibratoSpeed = x }
            if y > 0 { channels[ch].vibratoDepth = y }
        case 0x7: // Tremolo
            if x > 0 { channels[ch].tremoloSpeed = x }
            if y > 0 { channels[ch].tremoloDepth = y }
        case 0x8: // Set Panning (00..FF -> -1..+1)
            channels[ch].pan = (Float(param) / 127.5) - 1.0
        case 0x9: // Sample Offset
            if param > 0 { channels[ch].sampleOffsetMemory = Int(param) * 256 }
            channels[ch].samplePos = Double(channels[ch].sampleOffsetMemory)
        case 0xB: // Position Jump
            nextOrderOverride = Int(param)
            nextRowOverride = 0
        case 0xC: // Set Volume
            channels[ch].volume = min(64, Int(param))
        case 0xD: // Pattern Break (BCD)
            let targetRow = min(63, x * 10 + y)
            nextRowOverride = targetRow
            if nextOrderOverride == nil {
                nextOrderOverride = orderIndex + 1
            }
        case 0xE: // Extended ProTracker effects
            switch x {
            case 0x0: // E0x: Amiga LED filter (ProTracker / CIA-A PRA active-low: E00 = ON, E01 = OFF)
                ledFilterEnabled = (y == 0)
            case 0x1: // E1x: Fine slide up
                channels[ch].basePeriod = max(113, channels[ch].basePeriod - y)
                channels[ch].currentPeriod = channels[ch].basePeriod
            case 0x2: // E2x: Fine slide down
                channels[ch].basePeriod = min(856, channels[ch].basePeriod + y)
                channels[ch].currentPeriod = channels[ch].basePeriod
            case 0x5: // E5x: Set finetune
                channels[ch].finetune = PeriodTable.signedFinetune(from: UInt8(y))
            case 0x6: // E6x: Pattern loop
                if y == 0 {
                    channels[ch].loopRow = currentRow
                } else {
                    if channels[ch].loopCounter == 0 {
                        channels[ch].loopCounter = y
                        nextOrderOverride = orderIndex
                        nextRowOverride = channels[ch].loopRow
                    } else {
                        channels[ch].loopCounter -= 1
                        if channels[ch].loopCounter > 0 {
                            nextOrderOverride = orderIndex
                            nextRowOverride = channels[ch].loopRow
                        }
                    }
                }
            case 0xA: // EAx: Fine volume up
                channels[ch].volume = min(64, channels[ch].volume + y)
            case 0xB: // EBx: Fine volume down
                channels[ch].volume = max(0, channels[ch].volume - y)
            case 0xC: // EC0: Immediate note cut
                if y == 0 { channels[ch].volume = 0 }
            case 0xE: // EEx: Pattern delay
                patternDelayRemaining = y
            default:
                break
            }
        case 0xF: // Set Speed / Tempo
            if param > 0 && param <= 0x1F {
                speed = Int(param)
            } else if param >= 0x20 {
                bpm = Int(param)
            }
        default:
            break
        }
    }

    private func processSubTickEffects() {
        for ch in channels.indices {
            // Check pending delayed note (EDx)
            if let pending = channels[ch].pendingCell, currentTick == channels[ch].delayTicks {
                channels[ch].pendingCell = nil
                triggerCell(pending, channelIndex: ch)
                continue
            }

            let fx = channels[ch].currentEffect
            let param = channels[ch].currentParam
            let x = Int((param >> 4) & 0x0F)
            let y = Int(param & 0x0F)

            switch fx {
            case 0x0 where param != 0: // Arpeggio
                let step = currentTick % 3
                let semitones = step == 0 ? 0 : (step == 1 ? x : y)
                if let baseIdx = PeriodTable.nearestNoteIndex(forPeriod: UInt16(max(0, channels[ch].basePeriod)), finetune: channels[ch].finetune) {
                    channels[ch].currentPeriod = Int(PeriodTable.period(forNoteIndex: baseIdx + semitones, finetune: channels[ch].finetune))
                }
            case 0x1: // Portamento Up
                channels[ch].basePeriod = max(113, channels[ch].basePeriod - Int(param))
                channels[ch].currentPeriod = channels[ch].basePeriod
            case 0x2: // Portamento Down
                channels[ch].basePeriod = min(856, channels[ch].basePeriod + Int(param))
                channels[ch].currentPeriod = channels[ch].basePeriod
            case 0x3: // Tone Portamento
                applyTonePorta(&channels[ch])
            case 0x4: // Vibrato
                applyVibrato(&channels[ch])
            case 0x5: // Tone Portamento + Volume Slide
                applyTonePorta(&channels[ch])
                applyVolumeSlide(&channels[ch], x: x, y: y)
            case 0x6: // Vibrato + Volume Slide
                applyVibrato(&channels[ch])
                applyVolumeSlide(&channels[ch], x: x, y: y)
            case 0x7: // Tremolo
                let tableVal = Self.vibratoSine[channels[ch].tremoloPos & 31]
                let delta = (tableVal * channels[ch].tremoloDepth) / 64
                channels[ch].tremoloOffset = (channels[ch].tremoloPos & 32) == 0 ? delta : -delta
                channels[ch].tremoloPos = (channels[ch].tremoloPos + channels[ch].tremoloSpeed) & 63
            case 0xA: // Volume Slide
                applyVolumeSlide(&channels[ch], x: x, y: y)
            case 0xE:
                switch x {
                case 0x9: // Retrigger note every y ticks
                    if y > 0 && currentTick % y == 0 {
                        channels[ch].samplePos = 0.0
                        channels[ch].isActive = true
                    }
                case 0xC: // Note cut at tick y
                    if currentTick == y {
                        channels[ch].volume = 0
                    }
                default:
                    break
                }
            default:
                break
            }
        }
    }

    private func applyTonePorta(_ ch: inout ChannelState) {
        guard ch.portaTargetPeriod > 0 else { return }
        if ch.basePeriod < ch.portaTargetPeriod {
            ch.basePeriod = min(ch.portaTargetPeriod, ch.basePeriod + ch.portaSpeed)
        } else if ch.basePeriod > ch.portaTargetPeriod {
            ch.basePeriod = max(ch.portaTargetPeriod, ch.basePeriod - ch.portaSpeed)
        }
        ch.currentPeriod = ch.basePeriod
    }

    private func applyVibrato(_ ch: inout ChannelState) {
        let tableVal = Self.vibratoSine[ch.vibratoPos & 31]
        let delta = (tableVal * ch.vibratoDepth) / 128
        let signedDelta = (ch.vibratoPos & 32) == 0 ? delta : -delta
        ch.currentPeriod = max(113, min(856, ch.basePeriod + signedDelta))
        ch.vibratoPos = (ch.vibratoPos + ch.vibratoSpeed) & 63
    }

    private func applyVolumeSlide(_ ch: inout ChannelState, x: Int, y: Int) {
        if x > 0 {
            ch.volume = min(64, ch.volume + x)
        } else if y > 0 {
            ch.volume = max(0, ch.volume - y)
        }
    }

    private static func softLimit(_ x: Float) -> Float {
        let a = abs(x)
        if a <= 0.85 { return x }
        let excess = (a - 0.85) / 0.15
        let limited = 0.85 + 0.15 * tanh(excess)
        return x >= 0 ? min(0.999, limited) : max(-0.999, -limited)
    }

    private func advanceRow() {
        // Optional Bar Loop (e.g. 16-row section loop)
        if let loop = rowLoopRange {
            currentRow += 1
            if currentRow > loop.upperBound || currentRow < loop.lowerBound {
                currentRow = loop.lowerBound
            }
            return
        }

        if let targetOrder = nextOrderOverride {
            let targetRow = nextRowOverride ?? 0
            nextOrderOverride = nil
            nextRowOverride = nil
            if playPatternOnly {
                currentRow = targetRow
            } else {
                if targetOrder >= module.orders.count {
                    orderIndex = min(module.restartPosition, max(0, module.orders.count - 1))
                    songLoopCount += 1
                } else {
                    if targetOrder <= orderIndex {
                        songLoopCount += 1
                    }
                    orderIndex = max(0, targetOrder)
                }
                patternIndex = module.orders[orderIndex]
                currentRow = targetRow
            }
            return
        }

        currentRow += 1
        if currentRow >= 64 {
            currentRow = 0
            if !playPatternOnly {
                orderIndex += 1
                if orderIndex >= module.orders.count {
                    orderIndex = min(module.restartPosition, max(0, module.orders.count - 1))
                    songLoopCount += 1
                }
                patternIndex = module.orders[orderIndex]
            }
        }
    }

    private static func makeChannels(count: Int) -> [ChannelState] {
        // Classic Amiga Paula hard panning pattern: Ch 0 = L, Ch 1 = R, Ch 2 = R, Ch 3 = L (LRRL)
        let amigaPan4: [Float] = [-1.0, 1.0, 1.0, -1.0]
        return (0..<count).map { idx in
            var st = ChannelState()
            st.pan = amigaPan4[idx % 4]
            return st
        }
    }
}
