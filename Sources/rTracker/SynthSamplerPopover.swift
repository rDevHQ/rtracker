import SwiftUI
import CoreAudio
import TrackerCore

/// Dedicated Hardware Synth & Audio Sampler popover for capturing connected synths
/// directly into the selected 8-bit sample slot.
struct SynthSamplerPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let onDismiss: () -> Void

    @State private var inputDevices: [AudioInputDevice] = []
    @State private var midiDestinations: [MIDIDestinationInfo] = []

    @State private var selectedDeviceID: AudioDeviceID = 0 // 0 = System Default
    @State private var channelMode: InputChannelMode = .mix
    @State private var monitorInput: Bool = false
    @State private var waitForThreshold: Bool = true
    @State private var triggerThreshold: Float = 0.03
    @State private var durationSeconds: Double = 2.0 // 0 = manual
    @State private var selectedMIDIDest: Int = -1 // -1 = None
    @State private var midiChannel: Int = 1
    @State private var midiNote: UInt8 = 60 // C4

    // Multi-Note / Drum Kit Batch Mode
    @State private var isBatchMode: Bool = false
    @State private var batchCount: Int = 4
    @State private var batchStepSemitones: Int = 1

    private let durationChoices: [(label: String, sec: Double)] = [
        ("Manual", 0), ("1s", 1.0), ("2s", 2.0), ("4s", 4.0)
    ]

    private let midiNoteChoices: [(label: String, note: UInt8)] = [
        ("C-2 (48)", 48), ("C-3 (60)", 60), ("C-4 (72)", 72)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(vm.samplerState == .recording ? StudioTheme.coral : (vm.samplerState == .waitingForTrigger ? StudioTheme.amber : StudioTheme.cyan))
                        .frame(width: 7, height: 7)
                    Text("HARDWARE SYNTH SAMPLER")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textPrimary)
                }

                Spacer()

                Text(String(format: "SLOT %02X", vm.selectedSample))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.amber)

                Button {
                    refreshDevices()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 22, height: 20)
                        .background(StudioTheme.elevatedBg)
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("Refresh connected audio interfaces & MIDI synths")
            }

            Divider().overlay(StudioTheme.border)

            // Audio Input Device + Channel Mode
            VStack(alignment: .leading, spacing: 6) {
                Text("AUDIO INPUT (INTERFACE / USB SYNTH)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)

                Picker("", selection: $selectedDeviceID) {
                    Text("System Default Input").tag(AudioDeviceID(0))
                    ForEach(inputDevices) { dev in
                        Text("\(dev.name) (\(dev.channelCount) ch)").tag(dev.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                HStack {
                    Text("INPUT CH")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Spacer()
                    Picker("", selection: $channelMode) {
                        ForEach(InputChannelMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.mini)
                    .frame(width: 170)

                    Button {
                        monitorInput.toggle()
                    } label: {
                        Text("MON")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(monitorInput ? .black : StudioTheme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3.5)
                            .background(monitorInput ? StudioTheme.emerald : StudioTheme.elevatedBg)
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("Live input monitoring (hear your synth through rTracker while armed/sampling)")
                }
            }

            Divider().overlay(StudioTheme.border)

            // Auto-Trigger Threshold + Duration
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Toggle(isOn: $waitForThreshold) {
                        Text("WAIT FOR AUDIO TRANSIENT")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.textPrimary)
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)
                    .disabled(selectedMIDIDest >= 0)

                    Spacer()
                    Text("\(Int(triggerThreshold * 100))%")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.amber)
                }

                if waitForThreshold && selectedMIDIDest < 0 {
                    // Live Input Meter with Threshold Marker
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(StudioTheme.insetBg)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(vm.samplerState == .recording ? StudioTheme.coral : StudioTheme.emerald)
                                .frame(width: geo.size.width * CGFloat(min(1.0, max(0.0, vm.samplerInputLevel))))
                            Rectangle()
                                .fill(StudioTheme.amber)
                                .frame(width: 2)
                                .offset(x: geo.size.width * CGFloat(min(1.0, max(0.0, triggerThreshold))))
                        }
                    }
                    .frame(height: 10)

                    Slider(value: $triggerThreshold, in: 0.005...0.25)
                        .controlSize(.mini)
                        .tint(StudioTheme.amber)
                }

                HStack {
                    Text("CAPTURE LENGTH")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Spacer()
                    Picker("", selection: $durationSeconds) {
                        ForEach(durationChoices, id: \.sec) { choice in
                            Text(choice.label).tag(choice.sec)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.mini)
                    .frame(width: 205)
                }
            }

            Divider().overlay(StudioTheme.border)

            // Optional MIDI Auto-Trigger
            VStack(alignment: .leading, spacing: 6) {
                Text("MIDI AUTO-TRIGGER (OPTIONAL)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)

                Picker("", selection: $selectedMIDIDest) {
                    Text("Off (Play Synth Manually)").tag(-1)
                    ForEach(midiDestinations) { dest in
                        Text("Trigger: \(dest.name)").tag(dest.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                if selectedMIDIDest >= 0 {
                    HStack(spacing: 10) {
                        Stepper("Ch \(midiChannel)", value: $midiChannel, in: 1...16)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .controlSize(.mini)
                        Spacer()
                        Picker("", selection: $midiNote) {
                            ForEach(midiNoteChoices, id: \.note) { n in
                                Text(n.label).tag(n.note)
                            }
                        }
                        .controlSize(.mini)
                        .frame(width: 110)
                    }

                    // Multi-Note / Drum-Kit Batch Auto-Sampler
                    Toggle(isOn: $isBatchMode) {
                        Text("MULTI-NOTE / DRUM KIT BATCH")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.amber)
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)

                    if isBatchMode {
                        HStack(spacing: 8) {
                            Stepper("\(batchCount) notes", value: $batchCount, in: 2...8)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .controlSize(.mini)
                            Spacer()
                            Stepper("+\(batchStepSemitones) st", value: $batchStepSemitones, in: 1...12)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .controlSize(.mini)
                        }
                        Text("Fills slots \(String(format: "%02X..%02X", vm.selectedSample, min(31, vm.selectedSample + batchCount - 1))) automatically")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(StudioTheme.textMuted)
                    }
                }
            }

            Divider().overlay(StudioTheme.border)

            // Action Buttons
            HStack(spacing: 8) {
                if vm.samplerState == .waitingForTrigger {
                    Text("Waiting for synth note...")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.amber)
                } else if vm.samplerState == .recording {
                    Text("Sampling 8-bit PCM...")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.coral)
                } else {
                    Text("16.5 kHz · 8-bit · Auto-Trim")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(StudioTheme.textMuted)
                }

                Spacer()

                Button {
                    if vm.isSamplingAudio {
                        vm.stopAudioSampling()
                        onDismiss()
                    } else {
                        let baseCfg = SamplerConfig(
                            deviceID: selectedDeviceID == 0 ? nil : selectedDeviceID,
                            channelMode: channelMode,
                            monitorInput: monitorInput,
                            waitForThreshold: waitForThreshold,
                            triggerThreshold: triggerThreshold,
                            maxDurationSeconds: durationSeconds > 0 ? durationSeconds : (isBatchMode ? 1.0 : 0),
                            midiDestinationIndex: selectedMIDIDest >= 0 ? selectedMIDIDest : nil,
                            midiChannel: UInt8(max(0, min(15, midiChannel - 1))),
                            midiNote: midiNote
                        )
                        if selectedMIDIDest >= 0 && isBatchMode {
                            vm.startBatchMIDISampling(baseConfig: baseCfg, count: batchCount, semitoneStep: batchStepSemitones)
                        } else {
                            vm.startAudioSampling(config: baseCfg)
                        }
                    }
                } label: {
                    Text(vm.isSamplingAudio ? "STOP & LOAD" : (selectedMIDIDest >= 0 ? (isBatchMode ? "BATCH SAMPLE" : "MIDI SAMPLE") : (waitForThreshold ? "ARM & WAIT" : "START REC")))
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(vm.isSamplingAudio ? StudioTheme.coral : (selectedMIDIDest >= 0 ? StudioTheme.amber : StudioTheme.cyan))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 356)
        .background(StudioTheme.panelBg)
        .onAppear {
            refreshDevices()
        }
    }

    private func refreshDevices() {
        inputDevices = AudioSampler.availableInputDevices()
        midiDestinations = AudioSampler.availableMIDIDestinations()
    }
}
