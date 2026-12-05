import Foundation
import CoreMIDI
import TrackerCore

/// Routes a tracker sample slot (1..31) to an external hardware synth over CoreMIDI.
struct MIDISampleRoute: Equatable, Hashable {
    var destinationIndex: Int
    var midiChannel: UInt8 // 0..15
    var octaveOffset: Int = 0 // -2..+2
}

/// Manages CoreMIDI Output:
/// - 24 PPQN MIDI Clock Sync (0xF8) + Start (0xFA) / Stop (0xFC) locked to live BPM
/// - Sequencing external hardware synths from pattern rows via per-sample MIDI routes
final class MIDIOutputManager {
    private let lock = NSLock()
    private var clientRef = MIDIClientRef()
    private var outPortRef = MIDIPortRef()

    // MIDI Clock state
    private var clockTimer: DispatchSourceTimer?
    private let clockQueue = DispatchQueue(label: "rTracker.MIDIClock", qos: .userInteractive)
    private var clockEnabled = false
    private var clockDestinationIndex: Int = -1 // -1 = all destinations
    private var currentBPM: Int = 125
    private var isClockRunning = false

    // Active MIDI routes: sampleNumber (1..31) -> MIDISampleRoute
    private var sampleRoutes: [Int: MIDISampleRoute] = [:]
    // Active sounding note per tracker channel for clean Note-Off
    private var activeNotesByChannel: [Int: (dest: Int, midiCh: UInt8, note: UInt8)] = [:]
    // Remember last sample number per tracker channel
    private var lastSampleByChannel: [Int: Int] = [:]

    init() {
        ensureMIDIPort()
    }

    deinit {
        stopClock()
        sendAllNotesOff()
        if outPortRef != 0 { MIDIPortDispose(outPortRef) }
        if clientRef != 0 { MIDIClientDispose(clientRef) }
    }

    private func ensureMIDIPort() {
        if clientRef == 0 {
            MIDIClientCreateWithBlock("rTracker.MIDIOutManager" as CFString, &clientRef, nil)
        }
        if clientRef != 0 && outPortRef == 0 {
            MIDIOutputPortCreate(clientRef, "rTracker.MIDIOutPort" as CFString, &outPortRef)
        }
    }

    // MARK: - Routing Configuration

    func setRoutes(_ routes: [Int: MIDISampleRoute]) {
        lock.lock()
        self.sampleRoutes = routes
        lock.unlock()
    }

    func configureClock(enabled: Bool, destinationIndex: Int, bpm: Int) {
        lock.lock()
        let wasRunning = isClockRunning
        self.clockEnabled = enabled
        self.clockDestinationIndex = destinationIndex
        self.currentBPM = max(32, min(255, bpm))
        lock.unlock()

        if enabled && wasRunning {
            rescheduleClockTimer()
        } else if !enabled {
            stopClockTimerOnly()
        }
    }

    func updateBPM(_ bpm: Int) {
        let clamped = max(32, min(255, bpm))
        lock.lock()
        let changed = clamped != currentBPM
        currentBPM = clamped
        let shouldReschedule = changed && isClockRunning && clockEnabled
        lock.unlock()

        if shouldReschedule {
            rescheduleClockTimer()
        }
    }

    // MARK: - Transport Sync

    func startClock(bpm: Int) {
        lock.lock()
        currentBPM = max(32, min(255, bpm))
        isClockRunning = true
        let enabled = clockEnabled
        let dest = clockDestinationIndex
        lock.unlock()

        if enabled {
            sendRealtimeByte(0xFA, destinationIndex: dest) // MIDI Start
            rescheduleClockTimer()
        }
    }

    func stopClock() {
        lock.lock()
        let enabled = clockEnabled
        let dest = clockDestinationIndex
        isClockRunning = false
        lock.unlock()

        stopClockTimerOnly()
        if enabled {
            sendRealtimeByte(0xFC, destinationIndex: dest) // MIDI Stop
        }
        sendAllNotesOff()
    }

    private func rescheduleClockTimer() {
        stopClockTimerOnly()
        lock.lock()
        let bpm = currentBPM
        lock.unlock()

        let intervalNs = UInt64((60.0 / (Double(bpm) * 24.0)) * 1_000_000_000.0)
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: clockQueue)
        timer.schedule(deadline: .now(), repeating: .nanoseconds(Int(max(1_000_000, intervalNs))), leeway: .microseconds(250))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let active = self.isClockRunning && self.clockEnabled
            let dest = self.clockDestinationIndex
            self.lock.unlock()
            if active {
                self.sendRealtimeByte(0xF8, destinationIndex: dest) // 24 PPQN Clock Pulse
            }
        }
        clockTimer = timer
        timer.resume()
    }

    private func stopClockTimerOnly() {
        clockTimer?.cancel()
        clockTimer = nil
    }

    // MARK: - Pattern Row MIDI Sequencing

    /// Called on every pattern row by TrackerEngine to trigger routed external hardware synths.
    func handleRowTriggered(cells: [PatternCell], muted: Set<Int>, solo: Set<Int>) {
        lock.lock()
        let routes = sampleRoutes
        guard !routes.isEmpty else {
            lock.unlock()
            return
        }
        lock.unlock()

        for (ch, cell) in cells.enumerated() {
            let isMuted = !solo.isEmpty ? !solo.contains(ch) : muted.contains(ch)
            if isMuted { continue }

            lock.lock()
            if cell.sample > 0 {
                lastSampleByChannel[ch] = Int(cell.sample)
            }
            let smpNum = cell.sample > 0 ? Int(cell.sample) : (lastSampleByChannel[ch] ?? 0)
            let route = routes[smpNum]
            let prevActive = activeNotesByChannel[ch]
            lock.unlock()

            // Note Cut (ECx) or Volume 0 (C00) -> Note Off
            if (cell.effect == 0xE && (cell.effectParam >> 4) == 0xC) || (cell.effect == 0xC && cell.effectParam == 0) {
                if let prev = prevActive {
                    send3Bytes(0x80 | (prev.midiCh & 0x0F), prev.note, 0, destinationIndex: prev.dest)
                    lock.lock()
                    activeNotesByChannel.removeValue(forKey: ch)
                    lock.unlock()
                }
                continue
            }

            // New Note Trigger on a MIDI-routed sample slot
            if cell.period > 0, let route {
                // Release previous note on this channel first
                if let prev = prevActive {
                    send3Bytes(0x80 | (prev.midiCh & 0x0F), prev.note, 0, destinationIndex: prev.dest)
                }

                if let noteIdx = PeriodTable.nearestNoteIndex(forPeriod: cell.period) {
                    // ProTracker C-1 (0) -> MIDI 36 (C2) + optional octave offset
                    let midiNote = UInt8(max(0, min(127, noteIdx + 36 + route.octaveOffset * 12)))
                    let vel: UInt8
                    if cell.effect == 0xC {
                        vel = UInt8(max(1, min(127, Int(round(Double(min(64, Int(cell.effectParam))) / 64.0 * 127.0)))))
                    } else {
                        vel = 108
                    }
                    send3Bytes(0x90 | (route.midiChannel & 0x0F), midiNote, vel, destinationIndex: route.destinationIndex)
                    lock.lock()
                    activeNotesByChannel[ch] = (route.destinationIndex, route.midiChannel, midiNote)
                    lock.unlock()
                }
            } else if cell.effect == 0xC, let prev = prevActive {
                // Mid-note volume change -> MIDI CC 7 (Channel Volume)
                let ccVol = UInt8(max(0, min(127, Int(round(Double(min(64, Int(cell.effectParam))) / 64.0 * 127.0)))))
                send3Bytes(0xB0 | (prev.midiCh & 0x0F), 7, ccVol, destinationIndex: prev.dest)
            }
        }
    }

    func sendAllNotesOff() {
        lock.lock()
        let active = activeNotesByChannel
        activeNotesByChannel.removeAll()
        lock.unlock()

        for (_, item) in active {
            send3Bytes(0x80 | (item.midiCh & 0x0F), item.note, 0, destinationIndex: item.dest)
        }
    }

    // MARK: - Low-Level CoreMIDI Send

    private func send3Bytes(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, destinationIndex: Int) {
        ensureMIDIPort()
        guard outPortRef != 0 else { return }
        let destCount = MIDIGetNumberOfDestinations()
        guard destinationIndex >= 0 && destinationIndex < destCount else { return }

        let dest = MIDIGetDestination(destinationIndex)
        var packetList = MIDIPacketList()
        var packet = MIDIPacketListInit(&packetList)
        let bytes: [UInt8] = [b0, b1 & 0x7F, b2 & 0x7F]
        packet = MIDIPacketListAdd(&packetList, MemoryLayout<MIDIPacketList>.size, packet, 0, 3, bytes)
        MIDISend(outPortRef, dest, &packetList)
    }

    private func sendRealtimeByte(_ byte: UInt8, destinationIndex: Int) {
        ensureMIDIPort()
        guard outPortRef != 0 else { return }
        let destCount = MIDIGetNumberOfDestinations()
        guard destCount > 0 else { return }

        let targets: [Int] = destinationIndex >= 0 && destinationIndex < destCount
            ? [destinationIndex]
            : Array(0..<destCount)

        for idx in targets {
            let dest = MIDIGetDestination(idx)
            var packetList = MIDIPacketList()
            var packet = MIDIPacketListInit(&packetList)
            let bytes: [UInt8] = [byte]
            packet = MIDIPacketListAdd(&packetList, MemoryLayout<MIDIPacketList>.size, packet, 0, 1, bytes)
            MIDISend(outPortRef, dest, &packetList)
        }
    }
}
