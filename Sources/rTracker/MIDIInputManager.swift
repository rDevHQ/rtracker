import Foundation
import CoreMIDI

/// Native macOS CoreMIDI listener that automatically connects to USB/Bluetooth MIDI keyboards
/// and forwards Note-On, Control Change (Mod Wheel, Volume, Pan, Sustain, Filter), Pitch Bend,
/// and MIDI Transport events into the active rTracker tab.
final class MIDIInputManager {
    private var clientRef = MIDIClientRef()
    private var inputPortRef = MIDIPortRef()
    private var isStarted = false

    var onNoteOn: ((UInt8, UInt8) -> Void)?
    var onControlChange: ((UInt8, UInt8) -> Void)?
    var onPitchBend: ((Int) -> Void)? // -8192 .. +8191
    var onSourcesChanged: (([String]) -> Void)?

    deinit {
        stop()
    }

    func start() {
        guard !isStarted else { return }

        let clientStatus = MIDIClientCreateWithBlock("rTracker.MIDI" as CFString, &clientRef) { [weak self] notification in
            let msgID = notification.pointee.messageID
            if msgID == .msgObjectAdded || msgID == .msgObjectRemoved || msgID == .msgSetupChanged {
                self?.connectAllSources()
            }
        }
        guard clientStatus == noErr else { return }

        let portStatus = MIDIInputPortCreateWithProtocol(
            clientRef,
            "rTracker.Input" as CFString,
            ._1_0,
            &inputPortRef
        ) { [weak self] eventListPtr, _ in
            self?.handleEventList(eventListPtr)
        }
        guard portStatus == noErr else { return }

        isStarted = true
        connectAllSources()
    }

    func stop() {
        guard isStarted else { return }
        if inputPortRef != 0 {
            MIDIPortDispose(inputPortRef)
            inputPortRef = 0
        }
        if clientRef != 0 {
            MIDIClientDispose(clientRef)
            clientRef = 0
        }
        isStarted = false
    }

    private func connectAllSources() {
        let count = MIDIGetNumberOfSources()
        var names: [String] = []
        for i in 0..<count {
            let src = MIDIGetSource(i)
            MIDIPortConnectSource(inputPortRef, src, nil)
            var cfName: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &cfName) == noErr,
               let name = cfName?.takeRetainedValue() as String? {
                names.append(name)
            }
        }
        DispatchQueue.main.async { [weak self] in
            self?.onSourcesChanged?(names)
        }
    }

    private func handleEventList(_ listPtr: UnsafePointer<MIDIEventList>) {
        var packet = listPtr.pointee.packet
        for _ in 0..<listPtr.pointee.numPackets {
            let wordCount = Int(packet.wordCount)
            if wordCount > 0 {
                // MIDI 1.0 UMP packet: status in bits 16..23, data1 in bits 8..15, data2 in bits 0..7
                let word = packet.words.0
                let status = UInt8((word >> 16) & 0xFF)
                let data1 = UInt8((word >> 8) & 0x7F)
                let data2 = UInt8(word & 0x7F)
                let cmd = status & 0xF0

                if cmd == 0x90 && data2 > 0 {
                    DispatchQueue.main.async { [weak self] in
                        self?.onNoteOn?(data1, data2)
                    }
                } else if cmd == 0xB0 {
                    DispatchQueue.main.async { [weak self] in
                        self?.onControlChange?(data1, data2)
                    }
                } else if cmd == 0xE0 {
                    let raw14 = (Int(data2) << 7) | Int(data1)
                    let centered = raw14 - 8192
                    DispatchQueue.main.async { [weak self] in
                        self?.onPitchBend?(centered)
                    }
                }
            }
            packet = MIDIEventPacketNext(&packet).pointee
        }
    }
}
