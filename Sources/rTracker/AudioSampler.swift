import Foundation
import AVFoundation
import CoreAudio
import AudioToolbox
import CoreMIDI
import TrackerCore

struct AudioInputDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
    let channelCount: Int
}

struct MIDIDestinationInfo: Identifiable, Hashable {
    let id: Int // index in MIDIGetDestination
    let name: String
}

enum InputChannelMode: String, CaseIterable, Identifiable {
    case mix = "Mix"
    case left = "Ch 1 (L)"
    case right = "Ch 2 (R)"
    var id: String { rawValue }
}

enum SamplerState: Equatable {
    case idle
    case waitingForTrigger
    case recording
}

struct SamplerConfig {
    var deviceID: AudioDeviceID? = nil // nil = System Default
    var channelMode: InputChannelMode = .mix
    var monitorInput: Bool = false
    var waitForThreshold: Bool = true
    var triggerThreshold: Float = 0.03
    var maxDurationSeconds: Double = 4.0 // 0 = manual up to 6s
    var midiDestinationIndex: Int? = nil
    var midiChannel: UInt8 = 0 // 0..15
    var midiNote: UInt8 = 60 // C4 / MIDI 60
}

/// Hardware synth & microphone 8-bit PCM sampler with CoreAudio device selection,
/// threshold auto-trigger (with transient pre-roll), and optional CoreMIDI note triggering.
final class AudioSampler {
    private var captureEngine = AVAudioEngine()
    private let lock = NSLock()
    private var recordedMono: [Float] = []
    private var preRollBuffer: [Float] = []
    private var sourceSampleRate: Double = 44_100.0
    private var state: SamplerState = .idle
    private var config = SamplerConfig()

    // CoreMIDI Out for optional synth auto-trigger
    private var midiClient = MIDIClientRef()
    private var midiOutPort = MIDIPortRef()

    var onLevelUpdate: ((Float) -> Void)?
    var onStateChange: ((SamplerState) -> Void)?
    var onAutoStop: (() -> Void)?

    deinit {
        if state != .idle {
            _ = stopRecording(slotId: 1)
        }
        if midiOutPort != 0 { MIDIPortDispose(midiOutPort) }
        if midiClient != 0 { MIDIClientDispose(midiClient) }
    }

    // MARK: - Device Enumeration

    static func availableInputDevices() -> [AudioInputDevice] {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0, nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return []
        }

        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0, nil,
            &dataSize,
            &deviceIDs
        ) == noErr else {
            return []
        }

        var results: [AudioInputDevice] = []
        for devID in deviceIDs {
            let inputChannels = inputChannelCount(for: devID)
            guard inputChannels > 0 else { continue }
            let name = deviceName(for: devID) ?? "Audio Device \(devID)"
            results.append(AudioInputDevice(id: devID, name: name, channelCount: inputChannels))
        }
        return results
    }

    static func availableMIDIDestinations() -> [MIDIDestinationInfo] {
        let count = MIDIGetNumberOfDestinations()
        var list: [MIDIDestinationInfo] = []
        for i in 0..<count {
            let dest = MIDIGetDestination(i)
            var cfName: Unmanaged<CFString>?
            let name: String
            if MIDIObjectGetStringProperty(dest, kMIDIPropertyDisplayName, &cfName) == noErr,
               let n = cfName?.takeRetainedValue() as String? {
                name = n
            } else {
                name = "MIDI Out \(i + 1)"
            }
            list.append(MIDIDestinationInfo(id: i, name: name))
        }
        return list
    }

    private static func inputChannelCount(for deviceID: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr, size > 0 else {
            return 0
        }
        let rawPtr = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawPtr.deallocate() }
        let bufListPtr = rawPtr.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, bufListPtr) == noErr else {
            return 0
        }
        let abl = UnsafeMutableAudioBufferListPointer(bufListPtr)
        return abl.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func deviceName(for deviceID: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &name) == noErr else {
            return nil
        }
        return name?.takeRetainedValue() as String?
    }

    // MARK: - Capture Lifecycle

    func requestPermissionAndStart(config: SamplerConfig, onStarted: @escaping (Result<SamplerState, Error>) -> Void) {
        self.config = config
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            startEngine(config: config, onStarted: onStarted)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.startEngine(config: config, onStarted: onStarted)
                    } else {
                        onStarted(.failure(NSError(
                            domain: "rTracker.Sampler",
                            code: 1,
                            userInfo: [NSLocalizedDescriptionKey: "Microphone / audio input access was denied."]
                        )))
                    }
                }
            }
        default:
            onStarted(.failure(NSError(
                domain: "rTracker.Sampler",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Enable Microphone permission for rTracker in System Settings → Privacy & Security."]
            )))
        }
    }

    private func startEngine(config: SamplerConfig, onStarted: @escaping (Result<SamplerState, Error>) -> Void) {
        // Recreate AVAudioEngine cleanly when switching devices
        if captureEngine.isRunning {
            captureEngine.stop()
        }
        captureEngine = AVAudioEngine()
        let inputNode = captureEngine.inputNode

        // Bind to specific hardware AudioDeviceID if selected
        if var targetDeviceID = config.deviceID, let audioUnit = inputNode.audioUnit {
            let status = AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &targetDeviceID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            if status != noErr {
                onStarted(.failure(NSError(
                    domain: "rTracker.Sampler",
                    code: Int(status),
                    userInfo: [NSLocalizedDescriptionKey: "Could not select audio input device (OSStatus \(status))."]
                )))
                return
            }
        }

        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            onStarted(.failure(NSError(
                domain: "rTracker.Sampler",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Selected audio input device has no active channels."]
            )))
            return
        }

        let useMIDI = config.midiDestinationIndex != nil
        let initialState: SamplerState = (config.waitForThreshold && !useMIDI) ? .waitingForTrigger : .recording
        let maxSeconds = config.maxDurationSeconds > 0 ? min(6.0, config.maxDurationSeconds) : 6.0
        let maxFrames = Int(format.sampleRate * maxSeconds)
        let preRollCapacity = Int(format.sampleRate * 0.015) // 15 ms pre-roll for crisp transients

        lock.lock()
        recordedMono.removeAll(keepingCapacity: true)
        preRollBuffer.removeAll(keepingCapacity: true)
        sourceSampleRate = format.sampleRate
        state = initialState
        lock.unlock()

        let chMode = config.channelMode
        let threshold = config.triggerThreshold

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 512, format: format) { [weak self] buffer, _ in
            guard let self, let channelData = buffer.floatChannelData else { return }
            let frameLen = Int(buffer.frameLength)
            let chCount = Int(format.channelCount)
            var peak: Float = 0
            var transitionedToRecording = false

            self.lock.lock()
            guard self.state != .idle else {
                self.lock.unlock()
                return
            }

            for i in 0..<frameLen {
                let sample: Float
                switch chMode {
                case .left:
                    sample = channelData[0][i]
                case .right:
                    sample = chCount > 1 ? channelData[1][i] : channelData[0][i]
                case .mix:
                    var sum: Float = 0
                    for ch in 0..<chCount { sum += channelData[ch][i] }
                    sample = sum / Float(chCount)
                }

                let a = abs(sample)
                if a > peak { peak = a }

                if self.state == .waitingForTrigger {
                    self.preRollBuffer.append(sample)
                    if self.preRollBuffer.count > preRollCapacity {
                        self.preRollBuffer.removeFirst(self.preRollBuffer.count - preRollCapacity)
                    }
                    if a >= threshold {
                        self.state = .recording
                        self.recordedMono.append(contentsOf: self.preRollBuffer)
                        self.preRollBuffer.removeAll(keepingCapacity: false)
                        transitionedToRecording = true
                    }
                } else if self.state == .recording {
                    if self.recordedMono.count < maxFrames {
                        self.recordedMono.append(sample)
                    }
                }
            }

            let reachedLimit = self.state == .recording && self.recordedMono.count >= maxFrames
            self.lock.unlock()

            DispatchQueue.main.async { [weak self] in
                self?.onLevelUpdate?(min(1.0, peak * 1.4))
                if transitionedToRecording {
                    self?.onStateChange?(.recording)
                }
                if reachedLimit {
                    self?.onAutoStop?()
                }
            }
        }

        // Optional live input passthrough monitoring (hear your synth while dialing in gain/patches)
        if config.monitorInput {
            captureEngine.connect(inputNode, to: captureEngine.mainMixerNode, format: format)
            captureEngine.mainMixerNode.outputVolume = 1.0
        } else {
            captureEngine.mainMixerNode.outputVolume = 0.0
        }

        do {
            captureEngine.prepare()
            try captureEngine.start()

            // If MIDI Auto-Trigger is selected, fire Note-On now and schedule Note-Off!
            if let midiDestIdx = config.midiDestinationIndex {
                sendMIDIMessage(destinationIndex: midiDestIdx, status: 0x90 | (config.midiChannel & 0x0F), data1: config.midiNote, data2: 112)
                let noteHold = max(0.25, maxSeconds * 0.72)
                let ch = config.midiChannel
                let note = config.midiNote
                DispatchQueue.main.asyncAfter(deadline: .now() + noteHold) { [weak self] in
                    self?.sendMIDIMessage(destinationIndex: midiDestIdx, status: 0x80 | (ch & 0x0F), data1: note, data2: 0)
                }
            }

            onStarted(.success(initialState))
        } catch {
            inputNode.removeTap(onBus: 0)
            lock.lock()
            state = .idle
            lock.unlock()
            onStarted(.failure(error))
        }
    }

    func stopRecording(slotId: Int) -> Sample? {
        captureEngine.inputNode.removeTap(onBus: 0)
        if captureEngine.isRunning {
            captureEngine.stop()
        }

        // Send safety Note-Off if MIDI was used
        if let midiDestIdx = config.midiDestinationIndex {
            sendMIDIMessage(destinationIndex: midiDestIdx, status: 0x80 | (config.midiChannel & 0x0F), data1: config.midiNote, data2: 0)
        }

        lock.lock()
        state = .idle
        let captured = recordedMono
        let sr = sourceSampleRate
        recordedMono.removeAll()
        preRollBuffer.removeAll()
        lock.unlock()

        guard captured.count > 64 else { return nil }

        // Downsample to Amiga C-2 rate (16,574 Hz)
        let targetRate = 16_574.0
        let ratio = max(1.0, sr / targetRate)
        let outCount = min(131_070, Int(Double(captured.count) / ratio))
        let alignedCount = outCount % 2 == 0 ? outCount : outCount + 1
        var pcm = [Int8](repeating: 0, count: alignedCount)

        for i in 0..<outCount {
            let srcIdx = min(captured.count - 1, Int(Double(i) * ratio))
            let clamped = max(-1.0, min(1.0, captured[srcIdx]))
            pcm[i] = Int8(clamping: Int(round(clamped * 127.0)))
        }

        var sample = Sample(
            id: slotId,
            name: String(format: "Synth Smp %02X", slotId),
            data: pcm,
            finetune: 0,
            volume: 64
        )
        SampleDSP.trimSilence(&sample, threshold: 3)
        SampleDSP.normalize(&sample)
        return sample
    }

    // MARK: - CoreMIDI Output Trigger

    private func sendMIDIMessage(destinationIndex: Int, status: UInt8, data1: UInt8, data2: UInt8) {
        guard destinationIndex >= 0 && destinationIndex < MIDIGetNumberOfDestinations() else { return }
        if midiClient == 0 {
            guard MIDIClientCreateWithBlock("rTracker.MIDIOut" as CFString, &midiClient, nil) == noErr else { return }
        }
        if midiOutPort == 0 {
            guard MIDIOutputPortCreate(midiClient, "rTracker.OutPort" as CFString, &midiOutPort) == noErr else { return }
        }

        let dest = MIDIGetDestination(destinationIndex)
        var packetList = MIDIPacketList()
        var packet = MIDIPacketListInit(&packetList)
        let bytes: [UInt8] = [status, data1 & 0x7F, data2 & 0x7F]
        packet = MIDIPacketListAdd(&packetList, MemoryLayout<MIDIPacketList>.size, packet, 0, 3, bytes)
        MIDISend(midiOutPort, dest, &packetList)
    }
}
