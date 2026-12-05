import SwiftUI
import UniformTypeIdentifiers
import TrackerCore

// MARK: - Left Column: Full-Height Song Order / Pattern Sequencer

struct OrderSequencerSidebar: View {
    @ObservedObject var vm: TrackerViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 6) {
                Text("SONG ORDER")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                Text("\(vm.module.orders.count) POS")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textMuted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(StudioTheme.elevatedBg.opacity(0.65))

            Divider().overlay(StudioTheme.border)

            // Action strip
            HStack(spacing: 4) {
                SidebarIconButton(systemName: "plus", help: "Insert New Pattern") {
                    vm.insertOrderEntry(duplicateCurrent: false)
                }
                SidebarIconButton(systemName: "doc.on.doc", help: "Duplicate Current Pattern") {
                    vm.insertOrderEntry(duplicateCurrent: true)
                }
                SidebarIconButton(systemName: "minus", help: "Remove Order Entry") {
                    vm.removeSelectedOrderEntry()
                }
                Spacer()
                SidebarIconButton(systemName: "arrow.up", help: "Move Order Up") {
                    vm.moveSelectedOrderEntry(delta: -1)
                }
                SidebarIconButton(systemName: "arrow.down", help: "Move Order Down") {
                    vm.moveSelectedOrderEntry(delta: 1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(StudioTheme.panelBg)

            Divider().overlay(StudioTheme.border)

            // Column labels
            HStack {
                Text("POS")
                    .frame(width: 34, alignment: .leading)
                Text("PATTERN")
                Spacer()
            }
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(StudioTheme.textMuted)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(StudioTheme.insetBg)

            Divider().overlay(StudioTheme.subtleBorder)

            // Full-height scrollable Order list
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(vm.module.orders.enumerated()), id: \.offset) { idx, patNum in
                            let isSelected = idx == vm.selectedOrderIndex
                            let isPlayingHere = vm.isPlaying && idx == vm.playbackOrder

                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isPlayingHere ? StudioTheme.cyan : Color.clear)
                                    .frame(width: 5, height: 5)

                                Text(String(format: "%02X", idx))
                                    .font(StudioTheme.captionMono)
                                    .foregroundStyle(isSelected ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                                    .frame(width: 22, alignment: .leading)

                                Text(String(format: "PAT %02X", patNum))
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isSelected ? StudioTheme.amber : StudioTheme.textPrimary)

                                // Optional Section Label badge
                                if let label = vm.patternLabels[patNum], !label.isEmpty {
                                    Text(label)
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(StudioTheme.cyan)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(StudioTheme.cyan.opacity(0.14))
                                        .cornerRadius(3)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 4)

                                // Miniature Per-Channel Activity Minimap (visible when not showing +/- buttons)
                                if !isSelected {
                                    let activity = vm.patternChannelActivity(patternIndex: patNum)
                                    HStack(spacing: 2) {
                                        ForEach(Array(activity.prefix(8).enumerated()), id: \.offset) { _, density in
                                            RoundedRectangle(cornerRadius: 1)
                                                .fill(density > 0 ? StudioTheme.emerald.opacity(0.35 + 0.65 * density) : Color.white.opacity(0.06))
                                                .frame(width: 4, height: 11)
                                        }
                                    }
                                }

                                if isSelected {
                                    HStack(spacing: 3) {
                                        Button {
                                            vm.setOrderPattern(orderIndex: idx, patternIndex: max(0, patNum - 1))
                                        } label: {
                                            Image(systemName: "minus")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .frame(width: 18, height: 18)
                                                .background(StudioTheme.elevatedBg)
                                                .overlay(RoundedRectangle(cornerRadius: 3).stroke(StudioTheme.border, lineWidth: 1))
                                                .cornerRadius(3)
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            vm.setOrderPattern(orderIndex: idx, patternIndex: min(127, patNum + 1))
                                        } label: {
                                            Image(systemName: "plus")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .frame(width: 18, height: 18)
                                                .background(StudioTheme.elevatedBg)
                                                .overlay(RoundedRectangle(cornerRadius: 3).stroke(StudioTheme.border, lineWidth: 1))
                                                .cornerRadius(3)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                isSelected ? StudioTheme.cyan.opacity(0.15) :
                                (isPlayingHere ? StudioTheme.cyan.opacity(0.08) : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(isSelected ? StudioTheme.cyan.opacity(0.35) : Color.clear, lineWidth: 1)
                            )
                            .cornerRadius(5)
                            .contentShape(Rectangle())
                            .id(idx)
                            .onTapGesture {
                                vm.focusPane(.orders)
                                vm.selectOrder(idx)
                            }
                            .contextMenu {
                                Text(String(format: "Label Pattern %02X", patNum))
                                ForEach(["Intro", "Verse", "Chorus", "Lead", "Break", "Drop", "Outro"], id: \.self) { tag in
                                    Button(tag) {
                                        vm.setPatternLabel(tag, forPattern: patNum)
                                    }
                                }
                                Divider()
                                Button("Clear Label") {
                                    vm.setPatternLabel(nil, forPattern: patNum)
                                }
                            }
                        }
                    }
                    .padding(6)
                }
                .onChange(of: vm.selectedOrderIndex) { _, newIdx in
                    withAnimation(.linear(duration: 0.08)) {
                        proxy.scrollTo(newIdx, anchor: .center)
                    }
                }
            }
            .background(StudioTheme.insetBg)
        }
        .background(StudioTheme.panelBg)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(vm.focusedPane == .orders ? StudioTheme.cyan.opacity(0.6) : StudioTheme.border, lineWidth: 1)
        )
        .cornerRadius(8)
        .onTapGesture {
            vm.focusPane(.orders)
        }
    }
}

// MARK: - Right Column: Full-Height Sample Inspector (Top) + All 31 Samples (Below)

struct SampleBankSidebar: View {
    @ObservedObject var vm: TrackerViewModel
    @State private var isDrawMode = false
    @State private var showSamplerPopover = false
    @State private var showSlicerPopover = false
    @State private var dropTargetSlot: Int? = nil

    var body: some View {
        let smp = vm.currentSampleObj

        VStack(spacing: 0) {
            // Header + Actions
            HStack(spacing: 6) {
                Text("SAMPLES")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)

                Text(String(format: "#%02X", smp.id))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.amber)

                Spacer()

                Button {
                    vm.auditionSelectedSample(toggleIfLooped: true)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: vm.isPreviewLoopedPlaying ? "stop.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 9))
                        Text(vm.isPreviewLoopedPlaying ? "STOP" : "PLAY")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(vm.isPreviewLoopedPlaying ? .black : StudioTheme.textPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(vm.isPreviewLoopedPlaying ? StudioTheme.cyan : StudioTheme.elevatedBg)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(vm.isPreviewLoopedPlaying ? StudioTheme.cyan : StudioTheme.border, lineWidth: 1))
                    .cornerRadius(4)
                }
                .buttonStyle(.plain)

                Button {
                    if vm.isSamplingAudio && !showSamplerPopover {
                        vm.stopAudioSampling()
                    } else {
                        showSamplerPopover.toggle()
                    }
                } label: {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(vm.samplerState == .recording ? Color.black : (vm.samplerState == .waitingForTrigger ? Color.black : StudioTheme.coral))
                            .frame(width: 6, height: 6)
                        Text(vm.samplerState == .recording ? "STOP" : (vm.samplerState == .waitingForTrigger ? "WAIT" : "REC"))
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(vm.isSamplingAudio ? .black : StudioTheme.coral)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        vm.samplerState == .recording ? StudioTheme.coral :
                        (vm.samplerState == .waitingForTrigger ? StudioTheme.amber : StudioTheme.coral.opacity(0.14))
                    )
                    .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("Open Hardware Synth & Audio Sampler (select interface/USB synth, threshold trigger, MIDI auto-sample)")
                .popover(isPresented: $showSamplerPopover, arrowEdge: .leading) {
                    SynthSamplerPopover(vm: vm, onDismiss: { showSamplerPopover = false })
                }

                Button {
                    isDrawMode.toggle()
                    if isDrawMode {
                        vm.ensureDrawableSampleBuffer()
                    }
                } label: {
                    Text("DRAW")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(isDrawMode ? .black : StudioTheme.violet)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(isDrawMode ? StudioTheme.violet : StudioTheme.violet.opacity(0.14))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("ProTracker Freehand Wave Drawer — paint directly onto the waveform")

                Button {
                    vm.importSamplePanel()
                } label: {
                    Text("LOAD")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.cyan)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(StudioTheme.cyan.opacity(0.14))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("Load .wav, .aiff, or Amiga IFF 8SVX sample")

                Menu {
                    ForEach(["Drums", "Bass", "Chords & Stabs", "Leads & Pads"], id: \.self) { cat in
                        Section(cat) {
                            ForEach(AmigaLibraryPreset.allCases.filter { $0.category == cat }) { preset in
                                Button(preset.rawValue) {
                                    vm.loadLibraryPreset(preset)
                                }
                            }
                        }
                    }
                } label: {
                    Text("LIB")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.amber)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(StudioTheme.amber.opacity(0.14))
                        .cornerRadius(4)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Browse built-in Retro Amiga ST-01/ST-02 Sample Library")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(StudioTheme.elevatedBg.opacity(0.65))

            Divider().overlay(StudioTheme.border)

            // Top Inspector: Selected Sample Name, Waveform & Parameters
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Sample Name", text: Binding(
                        get: { smp.name },
                        set: { newName in
                            vm.updateSelectedSample { $0.name = String(newName.prefix(22)) }
                        }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(StudioTheme.insetBg)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
                    .cornerRadius(5)

                    Text("\(smp.data.count) B")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                }

                // Inline 3-Octave Audition Piano (C-1..B-3) — reflects keyboard/MIDI/mouse notes & toggles looped playback!
                SampleAuditionPianoView(
                    sample: smp,
                    activeNoteIndex: vm.activePreviewNoteIndex,
                    onClickNote: { noteIndex in
                        vm.playPreview(noteIndex: noteIndex, sampleNumber: smp.id, toggleIfSameLooped: true)
                    },
                    onDragNote: { noteIndex in
                        vm.playPreview(noteIndex: noteIndex, sampleNumber: smp.id, toggleIfSameLooped: false)
                    }
                )
                .frame(height: 46)

                // Generous Interactive Waveform Display (Draggable Loop Handles OR Freehand ProTracker Wave Drawing)
                SampleWaveformView(
                    sample: smp,
                    isDrawMode: isDrawMode,
                    isRecording: vm.isSamplingAudio,
                    recordingLevel: vm.samplerInputLevel,
                    onUpdateLoop: { newStart, newLen in
                        vm.updateSelectedSample { s in
                            s.loopStart = newStart
                            s.loopLength = newLen
                        }
                    },
                    onPaintWave: { a, b, v0, v1 in
                        vm.paintSampleWaveform(fromIndex: a, toIndex: b, fromValue: v0, toValue: v1)
                    },
                    onFinishPaint: {
                        vm.auditionSelectedSample()
                    }
                )
                .frame(height: 92)

                // Compact Sample DSP Toolbar
                HStack(spacing: 4) {
                    SampleDSPButton("NORM", disabled: smp.isEmpty) {
                        vm.applySampleDSP("Normalized") { SampleDSP.normalize(&$0) }
                    }
                    SampleDSPButton("FADE IN", disabled: smp.isEmpty) {
                        vm.applySampleDSP("Fade In") { SampleDSP.fadeIn(&$0) }
                    }
                    SampleDSPButton("FADE OUT", disabled: smp.isEmpty) {
                        vm.applySampleDSP("Fade Out") { SampleDSP.fadeOut(&$0) }
                    }
                    SampleDSPButton("REV", disabled: smp.isEmpty) {
                        vm.applySampleDSP("Reversed") { SampleDSP.reverse(&$0) }
                    }
                    SampleDSPButton("TRIM", disabled: smp.isEmpty) {
                        vm.applySampleDSP("Trimmed Silence") { SampleDSP.trimSilence(&$0) }
                    }
                    SampleDSPButton("+3dB", disabled: smp.isEmpty) {
                        vm.applySampleDSP("Boosted +3dB") { SampleDSP.boost(&$0) }
                    }
                    Button {
                        showSlicerPopover = true
                    } label: {
                        Text("SLICE")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(smp.isEmpty ? StudioTheme.textMuted : StudioTheme.emerald)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3.5)
                            .background(smp.isEmpty ? StudioTheme.insetBg : StudioTheme.emerald.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(smp.isEmpty ? StudioTheme.border : StudioTheme.emerald.opacity(0.35), lineWidth: 1))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .disabled(smp.isEmpty)
                    .help("Amiga 9xx Breakbeat Slicer — chop into 4/8/16 slices")
                    .popover(isPresented: $showSlicerPopover, arrowEdge: .leading) {
                        BreakbeatSlicerPopover(vm: vm, onDismiss: { showSlicerPopover = false })
                    }
                }

                // Volume, Finetune & Loop Controls
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("VOL")
                                .foregroundStyle(StudioTheme.textSecondary)
                            Spacer()
                            Text(String(format: "%02d", smp.volume))
                                .foregroundStyle(StudioTheme.amber)
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(smp.volume) },
                                set: { val in vm.updateSelectedSample { $0.volume = UInt8(val) } }
                            ),
                            in: 0...64,
                            step: 1
                        )
                        .controlSize(.mini)
                        .tint(StudioTheme.amber)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("FINE")
                                .foregroundStyle(StudioTheme.textSecondary)
                            Spacer()
                            Text(smp.finetune >= 0 ? "+\(smp.finetune)" : "\(smp.finetune)")
                                .foregroundStyle(StudioTheme.cyan)
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(smp.finetune) },
                                set: { val in vm.updateSelectedSample { $0.finetune = Int8(val) } }
                            ),
                            in: -8...7,
                            step: 1
                        )
                        .controlSize(.mini)
                        .tint(StudioTheme.cyan)
                    }

                    Button {
                        vm.updateSelectedSample { s in
                            if s.isLooped {
                                s.loopStart = 0
                                s.loopLength = 0
                            } else if s.data.count >= 4 {
                                s.loopStart = 0
                                s.loopLength = s.data.count
                            }
                        }
                    } label: {
                        Text("LOOP")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(smp.isLooped ? Color.black : StudioTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(smp.isLooped ? StudioTheme.emerald : StudioTheme.elevatedBg)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(smp.isLooped ? StudioTheme.emerald : StudioTheme.border, lineWidth: 1)
                            )
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(StudioTheme.panelBg)

            Divider().overlay(StudioTheme.border)

            // Sample List Column Header
            HStack(spacing: 8) {
                Text("#")
                    .frame(width: 22, alignment: .leading)
                Text("NAME")
                Spacer()
                Text("SIZE")
                    .frame(width: 52, alignment: .trailing)
                Text("VOL")
                    .frame(width: 26, alignment: .trailing)
            }
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(StudioTheme.textMuted)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(StudioTheme.insetBg)

            Divider().overlay(StudioTheme.subtleBorder)

            // Full-Height 31-Slot Sample Bank (with keyboard Up/Down auto-scroll & Space to audition)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(vm.module.samples) { sample in
                            let isSelected = sample.id == vm.selectedSample
                            HStack(spacing: 8) {
                                Text(String(format: "%02X", sample.id))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isSelected ? StudioTheme.amber : StudioTheme.textSecondary)
                                    .frame(width: 22, alignment: .leading)

                                Text(sample.name.isEmpty ? (sample.isEmpty ? "—" : "Sample \(sample.id)") : sample.name)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular, design: .monospaced))
                                    .foregroundStyle(sample.isEmpty ? StudioTheme.textMuted : StudioTheme.textPrimary)
                                    .lineLimit(1)

                                Spacer(minLength: 4)

                                if vm.midiSampleRoutes[sample.id] != nil {
                                    Text("MIDI")
                                        .font(.system(size: 7.5, weight: .black, design: .monospaced))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 3.5)
                                        .padding(.vertical, 1)
                                        .background(StudioTheme.emerald)
                                        .cornerRadius(2.5)
                                }

                                if sample.isLooped {
                                    Image(systemName: "repeat")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(StudioTheme.emerald)
                                }

                                Text(sample.isEmpty ? "" : "\(sample.data.count)")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(StudioTheme.textMuted)
                                    .frame(width: 48, alignment: .trailing)

                                Text(sample.isEmpty ? "" : String(format: "%02d", sample.volume))
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(isSelected ? StudioTheme.amber : StudioTheme.textSecondary)
                                    .frame(width: 22, alignment: .trailing)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                dropTargetSlot == sample.id ? StudioTheme.cyan.opacity(0.24) :
                                (isSelected ? StudioTheme.amber.opacity(0.16) : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(
                                        dropTargetSlot == sample.id ? StudioTheme.cyan :
                                        (isSelected ? StudioTheme.amber.opacity(0.45) : Color.clear),
                                        lineWidth: 1
                                    )
                            )
                            .cornerRadius(4)
                            .contentShape(Rectangle())
                            .id(sample.id)
                            .onTapGesture {
                                vm.focusPane(.samples)
                                vm.selectedSample = sample.id
                            }
                            .onTapGesture(count: 2) {
                                vm.focusPane(.samples)
                                vm.selectedSample = sample.id
                                vm.auditionSelectedSample(toggleIfLooped: true)
                            }
                            .onDrop(
                                of: [.fileURL],
                                isTargeted: Binding(
                                    get: { dropTargetSlot == sample.id },
                                    set: { targeted in dropTargetSlot = targeted ? sample.id : (dropTargetSlot == sample.id ? nil : dropTargetSlot) }
                                )
                            ) { providers in
                                guard let provider = providers.first else { return false }
                                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                                    guard let url else { return }
                                    Task { @MainActor in
                                        vm.importSample(from: url, intoSlot: sample.id)
                                    }
                                }
                                return true
                            }
                            .contextMenu {
                                Button("Audition Sample") {
                                    vm.selectedSample = sample.id
                                    vm.auditionSelectedSample(toggleIfLooped: true)
                                }
                                .disabled(sample.isEmpty)
                                Button("Export Sample as .wav...") {
                                    vm.exportSampleWAVPanel(slotId: sample.id)
                                }
                                .disabled(sample.isEmpty)
                                Divider()
                                Button("Clear Slot") {
                                    vm.clearSampleSlot(sample.id)
                                }
                                .disabled(sample.isEmpty)
                            }
                        }
                    }
                    .padding(6)
                }
                .onChange(of: vm.selectedSample) { _, newId in
                    withAnimation(.linear(duration: 0.08)) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
            .background(StudioTheme.insetBg)
        }
        .background(StudioTheme.panelBg)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(vm.focusedPane == .samples ? StudioTheme.amber.opacity(0.6) : StudioTheme.border, lineWidth: 1)
        )
        .cornerRadius(8)
        .onTapGesture {
            vm.focusPane(.samples)
        }
    }
}

/// Sleek 3-octave (C-1..B-3) interactive audition keyboard right above the sample waveform.
/// Displays live notes from QWERTY/MIDI/mouse and toggles looped sample playback on a second click.
private struct SampleAuditionPianoView: View {
    let sample: Sample
    let activeNoteIndex: Int?
    let onClickNote: (Int) -> Void
    let onDragNote: (Int) -> Void

    @State private var lastDraggedNoteIndex: Int?

    // 21 white keys across 3 octaves (C-1..B-3)
    private static let whiteKeyNoteIndices: [Int] = {
        let offsets = [0, 2, 4, 5, 7, 9, 11]
        var list: [Int] = []
        for oct in 0..<3 {
            for off in offsets { list.append(oct * 12 + off) }
        }
        return list
    }()

    // 15 black keys mapped to the white-key index they follow
    private static let blackKeys: [(noteIndex: Int, afterWhiteIndex: Int)] = {
        let pairs: [(Int, Int)] = [(1, 0), (3, 1), (6, 3), (8, 4), (10, 5)]
        var list: [(Int, Int)] = []
        for oct in 0..<3 {
            for (semi, wIdx) in pairs {
                list.append((oct * 12 + semi, oct * 7 + wIdx))
            }
        }
        return list
    }()

    var body: some View {
        GeometryReader { geo in
            let whiteCount = CGFloat(Self.whiteKeyNoteIndices.count) // 21
            let whiteW = geo.size.width / whiteCount
            let blackW = whiteW * 0.64
            let blackH = geo.size.height * 0.58

            ZStack(alignment: .topLeading) {
                // White keys
                HStack(spacing: 1) {
                    ForEach(Array(Self.whiteKeyNoteIndices.enumerated()), id: \.offset) { idx, noteIdx in
                        let isActive = activeNoteIndex == noteIdx
                        let isC = noteIdx % 12 == 0
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 2.5)
                                .fill(isActive ? StudioTheme.cyan : (sample.isEmpty ? Color(white: 0.28) : Color(white: 0.84)))
                            if isC {
                                Text("C\(noteIdx / 12 + 1)")
                                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isActive ? .black : StudioTheme.textSecondary)
                                    .padding(.bottom, 2)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }

                // Black keys
                ForEach(Self.blackKeys, id: \.noteIndex) { bk in
                    let isActive = activeNoteIndex == bk.noteIndex
                    let xPos = CGFloat(bk.afterWhiteIndex + 1) * whiteW - blackW / 2.0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isActive ? StudioTheme.amber : StudioTheme.windowBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(Color.black.opacity(0.85), lineWidth: 0.8)
                        )
                        .frame(width: blackW, height: blackH)
                        .offset(x: xPos, y: 0)
                }

                // Active note badge overlay
                if let active = activeNoteIndex {
                    Text(PeriodTable.noteString(forNoteIndex: active))
                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(StudioTheme.cyan)
                        .cornerRadius(3)
                        .padding(3)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !sample.isEmpty, geo.size.width > 0 else { return }
                        if let hit = noteIndex(at: value.location, size: geo.size, whiteW: whiteW, blackW: blackW, blackH: blackH) {
                            if lastDraggedNoteIndex == nil {
                                // Initial mouse-down click (toggles off if clicking the same playing looped key)
                                lastDraggedNoteIndex = hit
                                onClickNote(hit)
                            } else if lastDraggedNoteIndex != hit {
                                // Smooth drag-glissando onto a new key
                                lastDraggedNoteIndex = hit
                                onDragNote(hit)
                            }
                        }
                    }
                    .onEnded { _ in
                        lastDraggedNoteIndex = nil
                    }
            )
        }
        .padding(2)
        .background(StudioTheme.insetBg)
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(5)
        .opacity(sample.isEmpty ? 0.45 : 1.0)
        .help("Click or drag across keys to audition this sample (C-1..B-3) without editing the pattern")
    }

    private func noteIndex(at point: CGPoint, size: CGSize, whiteW: CGFloat, blackW: CGFloat, blackH: CGFloat) -> Int? {
        guard point.x >= 0, point.x <= size.width, point.y >= 0, point.y <= size.height else { return nil }
        // Check black keys first (they sit on top)
        if point.y <= blackH {
            for bk in Self.blackKeys {
                let xStart = CGFloat(bk.afterWhiteIndex + 1) * whiteW - blackW / 2.0
                if point.x >= xStart && point.x <= xStart + blackW {
                    return bk.noteIndex
                }
            }
        }
        // Fallback to white keys
        let whiteIdx = max(0, min(Self.whiteKeyNoteIndices.count - 1, Int(point.x / whiteW)))
        return Self.whiteKeyNoteIndices[whiteIdx]
    }
}

private struct SampleWaveformView: View {
    let sample: Sample
    let isDrawMode: Bool
    let isRecording: Bool
    let recordingLevel: Float
    let onUpdateLoop: (Int, Int) -> Void
    let onPaintWave: (Int, Int, Int8, Int8) -> Void
    let onFinishPaint: () -> Void

    @State private var draggingHandle: LoopHandle?
    @State private var lastPaintSampleIndex: Int?
    @State private var lastPaintValue: Int8?

    private enum LoopHandle {
        case start
        case end
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let midY = size.height / 2.0

                    // Baseline
                    var baseline = Path()
                    baseline.move(to: CGPoint(x: 0, y: midY))
                    baseline.addLine(to: CGPoint(x: size.width, y: midY))
                    context.stroke(baseline, with: .color(.white.opacity(0.09)), lineWidth: 1)

                    guard !sample.data.isEmpty else { return }
                    let total = sample.data.count

                    // Loop region highlight
                    if sample.isLooped {
                        let startX = size.width * CGFloat(sample.loopStart) / CGFloat(total)
                        let endX = size.width * CGFloat(sample.effectiveLoopEnd) / CGFloat(total)
                        let loopRect = CGRect(x: startX, y: 0, width: max(1, endX - startX), height: size.height)
                        context.fill(Path(loopRect), with: .color(StudioTheme.emerald.opacity(0.14)))
                        context.stroke(Path { p in
                            p.move(to: CGPoint(x: startX, y: 0))
                            p.addLine(to: CGPoint(x: startX, y: size.height))
                            p.move(to: CGPoint(x: endX, y: 0))
                            p.addLine(to: CGPoint(x: endX, y: size.height))
                        }, with: .color(StudioTheme.emerald.opacity(0.85)), lineWidth: 1.5)
                    }

                    // Downsample waveform for display width
                    let bins = max(1, Int(size.width))
                    var path = Path()
                    if total <= bins {
                        let step = size.width / CGFloat(max(1, total - 1))
                        for i in 0..<total {
                            let x = CGFloat(i) * step
                            let y = midY - (CGFloat(sample.data[i]) / 128.0) * (size.height * 0.45)
                            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    } else {
                        for px in 0..<bins {
                            let startIdx = px * total / bins
                            let endIdx = min(total, (px + 1) * total / bins)
                            var minV: Int8 = 127
                            var maxV: Int8 = -128
                            for i in startIdx..<max(startIdx + 1, endIdx) {
                                let v = sample.data[i]
                                if v < minV { minV = v }
                                if v > maxV { maxV = v }
                            }
                            let x = CGFloat(px)
                            let yTop = midY - (CGFloat(maxV) / 128.0) * (size.height * 0.45)
                            let yBot = midY - (CGFloat(minV) / 128.0) * (size.height * 0.45)
                            path.move(to: CGPoint(x: x, y: yTop))
                            path.addLine(to: CGPoint(x: x, y: max(yTop + 1, yBot)))
                        }
                    }
                    context.stroke(path, with: .color(StudioTheme.amber.opacity(0.92)), lineWidth: 1.2)
                }

                // Loop Handle Badges (L / R) when looped
                if sample.isLooped && !sample.data.isEmpty {
                    let total = CGFloat(sample.data.count)
                    let startX = geo.size.width * CGFloat(sample.loopStart) / total
                    let endX = geo.size.width * CGFloat(sample.effectiveLoopEnd) / total

                    Text("L")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(width: 12, height: 12)
                        .background(StudioTheme.emerald)
                        .cornerRadius(2)
                        .position(x: min(geo.size.width - 6, max(6, startX + 6)), y: 8)

                    Text("E")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(width: 12, height: 12)
                        .background(StudioTheme.emerald)
                        .cornerRadius(2)
                        .position(x: min(geo.size.width - 6, max(6, endX - 6)), y: 8)
                }
                // Recording Level Overlay when actively sampling
                if isRecording {
                    VStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Circle().fill(StudioTheme.coral).frame(width: 7, height: 7)
                            Text("SAMPLING 8-BIT AUDIO...")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.coral)
                        }
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.08))
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(StudioTheme.coral)
                                    .frame(width: barGeo.size.width * CGFloat(min(1.0, max(0.0, recordingLevel))))
                            }
                        }
                        .frame(height: 8)
                        .padding(.horizontal, 18)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(StudioTheme.insetBg.opacity(0.85))
                }

                // Draw Mode Badge
                if isDrawMode && !isRecording {
                    Text("DRAW WAVE")
                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(StudioTheme.violet)
                        .cornerRadius(3)
                        .padding(5)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !isRecording, sample.data.count >= 4, geo.size.width > 0, geo.size.height > 0 else { return }
                        let total = sample.data.count

                        // Freehand ProTracker Wave Drawing Mode
                        if isDrawMode {
                            let xRatio = max(0.0, min(1.0, value.location.x / geo.size.width))
                            let yRatio = max(0.0, min(1.0, value.location.y / geo.size.height))
                            let idx = min(total - 1, Int(round(xRatio * Double(total - 1))))
                            let signedVal = Int8(clamping: Int(round((0.5 - yRatio) * 2.0 * 124.0)))
                            let prevIdx = lastPaintSampleIndex ?? idx
                            let prevVal = lastPaintValue ?? signedVal
                            onPaintWave(prevIdx, idx, prevVal, signedVal)
                            lastPaintSampleIndex = idx
                            lastPaintValue = signedVal
                            return
                        }

                        // Loop Handle Dragging Mode (with zero-crossing snap)
                        guard sample.isLooped else { return }
                        let ratio = max(0.0, min(1.0, value.location.x / geo.size.width))
                        let rawIdx = Int(round(ratio * Double(total)))
                        let snapped = SampleDSP.snapToZeroCrossing(data: sample.data, around: rawIdx)

                        if draggingHandle == nil {
                            let startX = geo.size.width * CGFloat(sample.loopStart) / CGFloat(total)
                            let endX = geo.size.width * CGFloat(sample.effectiveLoopEnd) / CGFloat(total)
                            draggingHandle = abs(value.location.x - startX) <= abs(value.location.x - endX) ? .start : .end
                        }

                        switch draggingHandle {
                        case .start:
                            let newStart = max(0, min(sample.effectiveLoopEnd - 4, snapped))
                            let newLen = max(4, sample.effectiveLoopEnd - newStart)
                            onUpdateLoop(newStart, newLen)
                        case .end:
                            let newEnd = max(sample.loopStart + 4, min(total, snapped))
                            let newLen = max(4, newEnd - sample.loopStart)
                            onUpdateLoop(sample.loopStart, newLen)
                        case .none:
                            break
                        }
                    }
                    .onEnded { _ in
                        if isDrawMode {
                            lastPaintSampleIndex = nil
                            lastPaintValue = nil
                            onFinishPaint()
                        }
                        draggingHandle = nil
                    }
            )
        }
        .background(StudioTheme.insetBg)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isDrawMode ? StudioTheme.violet.opacity(0.75) : (isRecording ? StudioTheme.coral.opacity(0.75) : StudioTheme.border), lineWidth: 1)
        )
        .cornerRadius(6)
        .help(isDrawMode ? "Drag across the waveform to draw a custom chip wave" : (sample.isLooped ? "Drag loop start (L) or end (E) — snaps to zero-crossings" : "Enable LOOP to drag loop points or click DRAW to paint wave"))
    }
}

private struct SampleDSPButton: View {
    let title: String
    let disabled: Bool
    let action: () -> Void

    init(_ title: String, disabled: Bool, action: @escaping () -> Void) {
        self.title = title
        self.disabled = disabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundStyle(disabled ? StudioTheme.textMuted : StudioTheme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3.5)
                .background(StudioTheme.insetBg)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

private struct SidebarIconButton: View {
    let systemName: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(StudioTheme.textSecondary)
                .frame(width: 24, height: 22)
                .background(StudioTheme.elevatedBg)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
