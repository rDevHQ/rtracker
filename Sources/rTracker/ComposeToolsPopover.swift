import SwiftUI
import TrackerCore

/// Chord quality definitions for the Chord & Arpeggio Helper.
enum ChordQuality: String, CaseIterable, Identifiable {
    case minor = "Minor"
    case major = "Major"
    case sus4 = "Sus4"
    case sus2 = "Sus2"
    case dim = "Dim"
    case aug = "Aug"
    case min7 = "Min7"
    case maj7 = "Maj7"
    case dom7 = "Dom7"
    case octave = "Octave"

    var id: String { rawValue }

    var semitones: [Int] {
        switch self {
        case .minor:  return [0, 3, 7]
        case .major:  return [0, 4, 7]
        case .sus4:   return [0, 5, 7]
        case .sus2:   return [0, 2, 7]
        case .dim:    return [0, 3, 6]
        case .aug:    return [0, 4, 8]
        case .min7:   return [0, 3, 7, 10]
        case .maj7:   return [0, 4, 7, 11]
        case .dom7:   return [0, 4, 7, 10]
        case .octave: return [0, 12, 12]
        }
    }

    /// 0xy Arpeggio parameter using the 2nd and 3rd chord tones.
    var arpParam: UInt8 {
        let s = semitones
        let xInt = min(15, s.count > 1 ? s[1] : 0)
        let yInt = min(15, s.count > 2 ? s[2] : xInt)
        return (UInt8(xInt) << 4) | UInt8(yInt)
    }
}

/// Classic Amiga Echo / Delay Generator popover.
struct EchoGeneratorPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let onDismiss: () -> Void

    @State private var delayRows: Int = 3
    @State private var echoCount: Int = 2
    @State private var decayPercent: Double = 50
    @State private var targetChannelOffset: Int = 0 // 0 = same channel, 1 = next channel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AMIGA ECHO GENERATOR")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.cyan)
                Spacer()
                Text("CH \(String(format: "%02d", vm.cursorChannel + 1))")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.amber)
            }

            Text("Generates classic ProTracker volume-decaying echoes (Cxx) on empty rows without overwriting existing notes.")
                .font(.system(size: 10.5))
                .foregroundStyle(StudioTheme.textSecondary)

            Divider().overlay(StudioTheme.border)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("DELAY (ROWS)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Spacer()
                    Stepper("\(delayRows) rows", value: $delayRows, in: 1...8)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .controlSize(.small)
                }

                HStack {
                    Text("ECHO TAPS")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Spacer()
                    Stepper("\(echoCount)x", value: $echoCount, in: 1...4)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("VOLUME DECAY")
                            .foregroundStyle(StudioTheme.textSecondary)
                        Spacer()
                        Text("\(Int(decayPercent))% per tap")
                            .foregroundStyle(StudioTheme.emerald)
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    Slider(value: $decayPercent, in: 25...75, step: 5)
                        .controlSize(.mini)
                        .tint(StudioTheme.emerald)
                }

                Picker("Target", selection: $targetChannelOffset) {
                    Text("Same Channel (CH \(vm.cursorChannel + 1))").tag(0)
                    if vm.module.channelCount > 1 {
                        let nextCh = (vm.cursorChannel + 1) % vm.module.channelCount
                        Text("Next Channel (CH \(nextCh + 1))").tag(1)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            Divider().overlay(StudioTheme.border)

            HStack {
                Spacer()
                Button("Cancel") { onDismiss() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)

                Button {
                    let targetCh = (vm.cursorChannel + targetChannelOffset) % vm.module.channelCount
                    vm.applyChannelEcho(
                        sourceChannel: vm.cursorChannel,
                        targetChannel: targetCh,
                        delayRows: delayRows,
                        taps: echoCount,
                        decay: decayPercent / 100.0
                    )
                    onDismiss()
                } label: {
                    Text("APPLY ECHO")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(StudioTheme.cyan)
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 320)
        .background(StudioTheme.panelBg)
    }
}

/// Chord & Arpeggio Helper popover.
struct ChordHelperPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let onDismiss: () -> Void

    @State private var rootSemitone: Int = 9 // A
    @State private var octave: Int = 2
    @State private var quality: ChordQuality = .minor

    private var rootNoteIndex: Int {
        (octave - 1) * 12 + rootSemitone
    }

    private var chordName: String {
        "\(PeriodTable.noteNames[rootSemitone].replacingOccurrences(of: "-", with: ""))\(octave) \(quality.rawValue)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CHORD & ARP HELPER")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.amber)
                Spacer()
                Text(chordName)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.cyan)
            }

            Divider().overlay(StudioTheme.border)

            // Root note grid
            VStack(alignment: .leading, spacing: 4) {
                Text("ROOT NOTE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
                    ForEach(0..<12, id: \.self) { semi in
                        let label = PeriodTable.noteNames[semi].replacingOccurrences(of: "-", with: "")
                        Button(label) {
                            rootSemitone = semi
                            auditionRoot()
                        }
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(rootSemitone == semi ? .black : StudioTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(rootSemitone == semi ? StudioTheme.cyan : StudioTheme.elevatedBg)
                        .cornerRadius(4)
                        .buttonStyle(.plain)
                    }
                }
            }

            // Octave + Quality
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("OCTAVE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Picker("", selection: $octave) {
                        Text("1").tag(1)
                        Text("2").tag(2)
                        Text("3").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 110)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("QUALITY")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Picker("", selection: $quality) {
                        ForEach(ChordQuality.allCases) { q in
                            Text(q.rawValue).tag(q)
                        }
                    }
                    .controlSize(.small)
                }
            }

            // Preview of notes & 0xy code
            HStack(spacing: 8) {
                let notes = quality.semitones.map { PeriodTable.noteString(forNoteIndex: min(35, rootNoteIndex + $0)) }
                Text("Notes: \(notes.joined(separator: " · "))")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                Text(String(format: "0%02X", quality.arpParam))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.emerald)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(StudioTheme.emerald.opacity(0.14))
                    .cornerRadius(4)
            }

            Divider().overlay(StudioTheme.border)

            // Action Buttons
            HStack(spacing: 8) {
                Button {
                    vm.stampArpeggioChord(
                        row: vm.cursorRow,
                        channel: vm.cursorChannel,
                        rootNoteIndex: rootNoteIndex,
                        arpParam: quality.arpParam
                    )
                    onDismiss()
                } label: {
                    Text("STAMP 0xy ARP")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(StudioTheme.emerald)
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button {
                    vm.stampSpreadChord(
                        row: vm.cursorRow,
                        startChannel: vm.cursorChannel,
                        rootNoteIndex: rootNoteIndex,
                        semitones: quality.semitones
                    )
                    onDismiss()
                } label: {
                    Text("SPREAD CHANNELS")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(StudioTheme.amber)
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 330)
        .background(StudioTheme.panelBg)
    }

    private func auditionRoot() {
        let p = PeriodTable.period(forNoteIndex: min(35, max(0, rootNoteIndex)))
        vm.engine.triggerPreviewNote(period: p, sampleNumber: vm.selectedSample)
    }
}

/// Classic Amiga 9xx Breakbeat Slicer & Sample Chopper popover.
struct BreakbeatSlicerPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let onDismiss: () -> Void

    @State private var sliceCount: Int = 8
    @State private var transientBased: Bool = false
    @State private var rowStep: Int = 4

    private var sample: Sample { vm.currentSampleObj }
    private var offsets: [Int] {
        SampleDSP.detectSliceOffsets(data: sample.data, sliceCount: sliceCount, transientBased: transientBased)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AMIGA BREAKBEAT SLICER")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.emerald)
                Spacer()
                Text(String(format: "SMP %02X", sample.id))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.amber)
            }

            // Live slice markers preview on the waveform
            Canvas { context, size in
                let midY = size.height / 2
                guard !sample.data.isEmpty else { return }
                let total = sample.data.count
                let bins = max(1, Int(size.width))
                var wave = Path()
                for px in 0..<bins {
                    let sIdx = px * total / bins
                    let eIdx = min(total, (px + 1) * total / bins)
                    var maxAbs = 0
                    for i in sIdx..<max(sIdx + 1, eIdx) {
                        maxAbs = max(maxAbs, abs(Int(sample.data[i])))
                    }
                    let h = CGFloat(maxAbs) / 128.0 * (size.height * 0.44)
                    wave.move(to: CGPoint(x: CGFloat(px), y: midY - max(0.5, h)))
                    wave.addLine(to: CGPoint(x: CGFloat(px), y: midY + max(0.5, h)))
                }
                context.stroke(wave, with: .color(StudioTheme.amber.opacity(0.8)), lineWidth: 1)

                var markers = Path()
                for off in offsets {
                    let x = size.width * CGFloat(off) / CGFloat(total)
                    markers.move(to: CGPoint(x: x, y: 0))
                    markers.addLine(to: CGPoint(x: x, y: size.height))
                }
                context.stroke(markers, with: .color(StudioTheme.cyan.opacity(0.9)), lineWidth: 1.2)
            }
            .frame(height: 54)
            .background(StudioTheme.insetBg)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
            .cornerRadius(5)

            HStack {
                Text("SLICES")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                Picker("", selection: $sliceCount) {
                    Text("4").tag(4)
                    Text("8").tag(8)
                    Text("16").tag(16)
                }
                .pickerStyle(.segmented)
                .controlSize(.mini)
                .frame(width: 150)
            }

            HStack {
                Text("MODE")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                Picker("", selection: $transientBased) {
                    Text("Even Grid").tag(false)
                    Text("Transients").tag(true)
                }
                .pickerStyle(.segmented)
                .controlSize(.mini)
                .frame(width: 170)
            }

            HStack {
                Text("PATTERN STEP")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Spacer()
                Stepper("\(rowStep) rows", value: $rowStep, in: 1...8)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .controlSize(.mini)
            }

            Divider().overlay(StudioTheme.border)

            HStack(spacing: 8) {
                Button {
                    vm.stampBreakbeatSlices(sliceCount: sliceCount, transientBased: transientBased, rowStep: rowStep)
                    onDismiss()
                } label: {
                    Text("STAMP 9xx CH \(vm.cursorChannel + 1)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(StudioTheme.emerald)
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button {
                    vm.splitSampleSlicesToSlots(sliceCount: sliceCount, transientBased: transientBased)
                    onDismiss()
                } label: {
                    Text("SPLIT TO SLOTS")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(StudioTheme.cyan)
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 330)
        .background(StudioTheme.panelBg)
    }
}
